// Foto de perfil: corta em quadrado e reduz para 256 px em JPG (a foto do celular tem vários MB e
// o bucket "fotos" aceita até 2 MB). Usado pela versão real e pela de demonstração.
const LADO = 256

export function reduzirImagem(arquivo: File): Promise<Blob> {
  return new Promise((resolver, rejeitar) => {
    if (!arquivo.type.startsWith('image/')) return rejeitar(new Error('Escolha um arquivo de imagem (JPG, PNG ou WebP).'))
    const url = URL.createObjectURL(arquivo)
    const img = new Image()
    img.onload = () => {
      URL.revokeObjectURL(url)
      const lado = Math.min(img.width, img.height)
      const canvas = document.createElement('canvas')
      canvas.width = canvas.height = LADO
      const ctx = canvas.getContext('2d')
      if (!ctx) return rejeitar(new Error('Não foi possível processar a imagem.'))
      ctx.drawImage(img, (img.width - lado) / 2, (img.height - lado) / 2, lado, lado, 0, 0, LADO, LADO)
      canvas.toBlob((b) => (b ? resolver(b) : rejeitar(new Error('Não foi possível processar a imagem.'))), 'image/jpeg', 0.85)
    }
    img.onerror = () => {
      URL.revokeObjectURL(url)
      rejeitar(new Error('Esse arquivo não parece ser uma imagem válida. Use JPG, PNG ou WebP.'))
    }
    img.src = url
  })
}
