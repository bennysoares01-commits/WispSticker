# WispSticker

Versao 0.7.3 - pacotes de figurinhas pra galera, by Benny.

App leve (v0.7.1): saiu o conversor pesado que deixava o APK com
98MB. Video da galeria nao vira figurinha dentro do app (se
compartilhar um video pro WispSticker, ele avisa); gif e
figurinha animada compartilhada do WhatsApp continuam animadas.
O APK agora sai separado por arquitetura (arm64 e arm): no
Galaxy instala o app-arm64-v8a-release.apk.

Correcao v0.7.1 (compartilhar do WhatsApp abria vazio): a leitura
do compartilhamento agora pega as midias pelo ClipData (e pra elas
que vale a permissao temporaria do Android), depois pelo
EXTRA_STREAM e pelo data, descobre o formato real pelos bytes
(figurinha WebP mesmo com tipo generico) e, se alguma midia nao
der pra ler, carrega as outras e avisa quantas falharam.

Correcao v0.7.3 (compartilhar do WhatsApp ainda falhava): a
figurinha compartilhada pode vir como arquivo sem a permissao
temporaria de leitura do Android. Agora o app copia na hora,
tenta o arquivo direto e a galeria pelo nome, pede a permissao
de fotos se precisar e tenta de novo sozinho. O painel do dono
mostra o diagnostico do ultimo compartilhar.

Novidade v0.7.2: quem criou o proprio pacote pode apagar ele.
Em Meus pacotes, o card tem o icone de apagar e, dentro do
pacote, tem o botao Apagar meu pacote (e o icone no topo).
Sempre pede confirmacao antes, pra nao apagar sem querer, e
apaga o pacote e os arquivos dele do aparelho. Se o pacote ja
foi adicionado no WhatsApp, ele continua la. O dono continua
apagando os pacotes dele no painel, agora tambem com
confirmacao.

App 100% no aparelho, sem servidor e sem curtidas. O app comeca
sem pacotes de exemplo: as figurinhas sao as que o dono coloca no
painel dele e as que cada pessoa cria. Busca por nome e categoria.

Criar figurinhas e painel do dono usam o mesmo editor:
- Escolher foto ou gif do celular (3 a 15 por pacote).
- Tocar numa figurinha abre o editor: forma do recorte (quadrado,
  inteira, circulo, coracao, estrela, arredondado), zoom e posicao
  arrastando/pincando, trecho do gif/animada (comeco e duracao,
  ate 10 segundos) e audio .opus opcional por figurinha.
- Nenhuma figurinha com borda branca.
- Pacote parado e pacote animado sao separados, como o WhatsApp
  exige: nao mistura foto com gif/animada no mesmo pacote.

Formatos que o WhatsApp aceita, ja preparados pelo app:
- Parada: WebP 512x512 ate 100KB.
- Animada (gif ou figurinha animada compartilhada): WebP animado
  512x512 ate 500KB e 10s, qualidade/quadros ajustados sozinhos
  ate caber, sem conversor pesado.
- Audio: .opus pronto por figurinha (formato dos audios do
  WhatsApp, de preferencia ate 10s), toca quando a pessoa aperta
  a figurinha no WhatsApp. Outro formato (mp3, m4a) nao entra,
  porque nao ha conversor no app leve. Precisa do WhatsApp
  atualizado (Android 2.26.48.10 ou mais novo); em versao antiga
  o pacote entra sem som.

Compartilhar pro app (v0.6.0): o WispSticker aparece no
compartilhar do Android pra imagem e gif (video so pra avisar
que nao vira figurinha). No WhatsApp, e
segurar nas figurinhas, compartilhar e escolher o WispSticker:
ele abre direto na criacao do pacote com as midias ja carregadas
(ate 15 por pacote; se vier mais, usa as 15 primeiras e avisa).
Se quem compartilha e o dono, abre como pacote do dono, Normal ou
Premium com preco; pra outra pessoa, pacote dela. Figurinha
animada compartilhada em WebP e reconhecida como animada. Sem
servidor e sem bot: tudo acontece neste aparelho. Pacote precisa
de pelo menos 3 figurinhas; se compartilhar 1 ou 2, da pra
completar escolhendo mais na tela de criacao.

Contador e descricao no WhatsApp (v0.6.1): o painel do dono
mostra o total de figurinhas e de pacotes no app (e os do
catalogo dele), atualizando conforme ele coloca figurinhas.
Isso aparece so no painel do dono, pra ninguem mais; a tela
inicial e a parte de guardar/criar figurinhas nao mostram
contador nenhum. So o dono edita a descricao que aparece na
figurinha no WhatsApp (nome do pacote e autor/editora), ao
criar o pacote no painel ou tocando no selo de um pacote dele;
pessoa comum nao edita descricao de pacote alheio.

Login com e-mail e senha guardados no aparelho (senha so em hash
com sal), painel do dono so pro e-mail dele, botao flutuante pro
canal do criador e espaco de anuncio pronto embaixo.

Premium sem anuncios nas configuracoes e figurinhas Premium:
no painel do dono, criar pacote normal ou Premium (preco proprio
ou preco geral). Pacote Premium aparece com selo e previa (as 3
primeiras visiveis, o resto borrado com cadeado); apertar pra
comprar vai direto pra tela do Pix copia e cola (BR Code com
CRC16) e chave Pix pra copiar, igual ao WisPainel. A pessoa paga,
o dono libera no painel dele escolhendo o e-mail e o que liberar
(sem anuncios ou um pacote Premium), gera o codigo, ela cola no
app e libera. O dono escolhe os dois valores no painel: acabar
com anuncios e figurinhas Premium (geral e/ou por pacote; pacote
existente muda tocando no selo dele no painel). Pedidos e
liberacoes ficam registrados no painel. Sem servidor: o registro
e deste aparelho e pedido de outro celular nao chega sozinho; a
pessoa chama o dono com comprovante e e-mail. Precos padrao no
config do projeto; ajuste no painel vale neste aparelho, pra todo
mundo entra na proxima versao. Visual azul/roxo profissional:
fundo com brilho, cards com gradiente/sombra, selo Premium
dourado e entrada suave dos cards. Adicionar pacote ao WhatsApp
com nome WispSticker + nome do pacote.

## Como compilar

Push pra branch main do repositorio WispSticker no GitHub; o Actions
compila e publica o artefato WispSticker-APK. Instalar por cima
mantem conta e pacotes deste aparelho. Pacotes criados em versoes
anteriores continuam abrindo; se algum tinha contorno branco
antigo, ele ja esta gravado na imagem daquele pacote.

## Honestidade da v0.7.2

- Sem conversor pesado: gif vira WebP animado com os quadros
  decodificados pelo Flutter e comprimidos pelo Android; audio
  so .opus pronto; video da galeria nao vira figurinha.
- So o aparelho confirma: compilar no Actions, o WispSticker
  aparecendo no compartilhar do WhatsApp e abrindo o pacote com
  as figurinhas compartilhadas, visual novo,
  pacote Premium bloqueado/comprado/liberado, editar uma
  figurinha de cada forma, pacote animado de gif e de figurinha
  compartilhada entrando no WhatsApp real, o aviso ao compartilhar
  video, o tamanho final do APK e o som tocando ao apertar.
- Anuncios: o espaco do banner esta pronto embaixo; o codigo de
  anuncio entra depois.
