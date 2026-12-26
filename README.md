# WispSticker

Versao 0.2.3 - pacotes de figurinhas pra galera, by Benny.

Catalogo expandido: 85 pacotes e 1020 figurinhas - 35 de animes
variados, 12 dos meses do ano, fofas, animais, zoeira, frases,
datas, futebol, musica, escola, games, amor, atitude e comida.
Busca por nome, categoria ou frase, sem precisar de acento.

App azul e roxo estilo iPhone: animes variados, meses do ano, fofas,
zoeira jovem e muito mais, com busca, curtidas, downloads, criar as
proprias figurinhas (publico ou privado), painel do dono pra adicionar
pacote pra todo mundo e botao flutuante pro canal do criador.
Figurinhas originais desenhadas pelo app, sem imagem de terceiros e
sem figurinha de velho.

## Como compilar

Push pra branch main do repositorio WispSticker no GitHub; o Actions
compila e publica o artefato WispSticker-APK.

## Servidor

Na pasta server: `OWNER_PASSWORD='sua-senha' node index.js` (porta 8791).
Sem Firebase. O endereco do servidor fica nos tres pontinhos do app,
nunca na tela de login.

## Conta sem servidor (v0.2.3)

Criar conta e entrar funcionam sem servidor: a conta fica guardada
no aparelho (senha so em hash com sal), o catalogo completo abre,
da pra criar pacote privado e curtir offline. Quando o servidor
estiver ligado, o app sincroniza a conta, pacotes publicados,
curtidas e downloads, e o painel do dono volta a valer. Erro de
conexao nunca aparece cru pra pessoa.

## Honestidade da v0.2

- Adicionar pacote usa a integracao oficial de sticker packs do
  WhatsApp Android; so o aparelho confirma no WhatsApp real.
- Figurinha com audio: o WhatsApp ainda nao permite audio dentro de
  pacote de figurinhas; os pacotes vao sem som por enquanto.
- Anuncios: o espaco do banner esta pronto embaixo; o codigo de
  anuncio entra depois.
