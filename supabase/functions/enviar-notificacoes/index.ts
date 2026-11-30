// Função que envia as notificações (Web Push).
// Quem chama é o banco (chamar_envio, via pg_net), com o header x-segredo.
// Ela pega os avisos da fila, manda um push para cada aparelho e marca como enviados.
// Roda no Deno (Supabase Edge Functions), não no build do site.

import { createClient } from "npm:@supabase/supabase-js@2.118.0";
import webpush from "npm:web-push@3.6.7";

// Uma linha por aparelho (ver pegar_para_envio no banco).
type Linha = {
  fila_id: string;
  titulo: string;
  corpo: string;
  url: string;
  endpoint: string;
  p256dh: string;
  auth: string;
  tipo: string;
};

const TTL_SEGUNDOS = 3600; // se o aparelho estiver desligado, o aviso vale por 1 hora
const TEMPO_LIMITE_MS = 10_000; // cada push espera no máximo 10 s pelo serviço de entrega
const LOTE = 100;

// Compara os textos sem parar no primeiro caractere diferente.
function iguais(a: string, b: string): boolean {
  const ta = new TextEncoder().encode(a);
  const tb = new TextEncoder().encode(b);
  let diferenca = ta.length ^ tb.length;
  for (let i = 0; i < Math.max(ta.length, tb.length); i++) {
    diferenca |= (ta[i] ?? 0) ^ (tb[i] ?? 0);
  }
  return diferenca === 0;
}

function responder(corpo: unknown, status = 200): Response {
  return new Response(JSON.stringify(corpo), {
    status,
    headers: { "Content-Type": "application/json" },
  });
}

Deno.serve(async (req) => {
  const segredo = Deno.env.get("NOTIFICACOES_SEGREDO");
  const urlBanco = Deno.env.get("SUPABASE_URL");
  const chaveServico = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
  const vapidPublica = Deno.env.get("VAPID_PUBLICA");
  const vapidPrivada = Deno.env.get("VAPID_PRIVADA");
  const vapidContato = Deno.env.get("VAPID_CONTATO");

  // Falta configuração: avisa só o nome do que falta, nunca o valor.
  const faltando = Object.entries({
    NOTIFICACOES_SEGREDO: segredo,
    SUPABASE_URL: urlBanco,
    SUPABASE_SERVICE_ROLE_KEY: chaveServico,
    VAPID_PUBLICA: vapidPublica,
    VAPID_PRIVADA: vapidPrivada,
    VAPID_CONTATO: vapidContato,
  })
    .filter(([, valor]) => !valor)
    .map(([nome]) => nome);
  if (faltando.length > 0) {
    console.error("Configuração incompleta, faltam:", faltando.join(", "));
    return responder({ erro: "Função mal configurada" }, 500);
  }

  if (req.method !== "POST") {
    return responder({ erro: "Use POST" }, 405);
  }
  if (!iguais(req.headers.get("x-segredo") ?? "", segredo!)) {
    return responder({ erro: "Não autorizado" }, 401);
  }

  webpush.setVapidDetails(vapidContato!, vapidPublica!, vapidPrivada!);
  const banco = createClient(urlBanco!, chaveServico!, {
    auth: { persistSession: false },
  });

  let enviadas = 0; // avisos da fila marcados como enviados
  let vencidos = 0; // aparelhos apagados (404/410)
  let falhas = 0; // pushes que deram erro por outro motivo

  try {
    while (true) {
      const { data, error } = await banco.rpc("pegar_para_envio", {
        p_limite: LOTE,
      });
      if (error) throw new Error(`pegar_para_envio: ${error.message}`);
      const linhas = (data ?? []) as Linha[];
      if (linhas.length === 0) break;

      // Junta os aparelhos de cada aviso da fila.
      const porAviso = new Map<string, Linha[]>();
      for (const l of linhas) {
        const lista = porAviso.get(l.fila_id) ?? [];
        lista.push(l);
        porAviso.set(l.fila_id, lista);
      }

      for (const [id, aparelhos] of porAviso) {
        let recebeu = 0;
        let venceu = 0;
        let falhou = 0;
        for (const l of aparelhos) {
          try {
            await webpush.sendNotification(
              { endpoint: l.endpoint, keys: { p256dh: l.p256dh, auth: l.auth } },
              JSON.stringify({
                titulo: l.titulo,
                corpo: l.corpo,
                url: l.url,
                tipo: l.tipo,
              }),
              { TTL: TTL_SEGUNDOS, timeout: TEMPO_LIMITE_MS },
            );
            recebeu++;
          } catch (e) {
            const status = (e as { statusCode?: number }).statusCode;
            if (status === 404 || status === 410) {
              // O aparelho não existe mais: apaga para não tentar de novo.
              venceu++;
              vencidos++;
              const { error: erroApagar } = await banco.rpc(
                "apagar_aparelho_vencido",
                { p_endpoint: l.endpoint },
              );
              if (erroApagar) {
                console.error("apagar_aparelho_vencido:", erroApagar.message);
              }
            } else {
              falhou++;
              falhas++;
              console.error("Falha ao enviar push, status:", status ?? "desconhecido");
            }
          }
        }

        // Marca o aviso logo que todos os aparelhos dele terminaram (não só no fim
        // do lote), para outra execução não pegar de novo o que já saiu.
        // Marca se pelo menos um aparelho recebeu ou todos estavam vencidos.
        // Se todos falharam por outro erro, fica para a próxima rodada.
        if (recebeu > 0 || (falhou === 0 && venceu > 0)) {
          const { error: erroMarcar } = await banco.rpc("marcar_enviadas", {
            p_ids: [id],
          });
          if (erroMarcar) throw new Error(`marcar_enviadas: ${erroMarcar.message}`);
          enviadas++;
        }
      }
    }
  } catch (e) {
    console.error("Erro no envio:", (e as Error).message);
    return responder({ erro: "Erro no envio", enviadas, vencidos, falhas }, 500);
  }

  return responder({ enviadas, vencidos, falhas });
});
