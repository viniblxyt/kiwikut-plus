# KiwiKut+

Editor de vídeo para celular, remasterização do KiwiKut. Feito em Flutter, com um só código para Android e iPhone, e FFmpeg para montar o vídeo final no próprio aparelho.

## Baixar

Os arquivos ficam em **Releases**, à direita na página do repositório.

- **Android:** `KiwiKut-plus-<versão>.apk`. Abra o arquivo no celular e permita instalar apps desta fonte. A versão `-arm64` é menor e serve para a maioria dos celulares atuais.
- **iPhone:** `KiwiKut-plus-<versão>-sem-assinatura.ipa`. O iOS só instala apps assinados, então assine com uma conta de desenvolvedor Apple ou use um app de sideload (AltStore, Sideloadly).

## O que dá para fazer

- Projetos ("Kuts") com nome, duplicar, renomear e lixeira por 30 dias.
- Importar vídeos e fotos da galeria ou dos arquivos, gravar com a câmera, telas de cor.
- Timeline com miniaturas, pinça para zoom, cortar pelas pontas, dividir, duplicar, mover e excluir.
- Velocidade de 0,25x a 4x, volume e mudo, girar, espelhar, enquadrar (caber, preencher ou fundo desfocado) e zoom.
- 14 filtros e ajustes de brilho, contraste, saturação, desfoque e vinheta.
- Transições pelo preto ou pelo branco.
- Textos, legendas e figurinhas com 10 fontes, cor, fundo, contorno, sombra, entrada e saída suaves. Arraste, gire e mude o tamanho direto na prévia.
- Música do aparelho, som de outro vídeo, narração gravada, extrair o som de um clipe, com volume e fade.
- Congelar quadro, desfazer e refazer, salvamento automático.
- Formatos 9:16, 16:9, 1:1, 4:5, 3:4, 4:3 e 21:9 com cor de fundo.
- Exportação MP4 em 480p, 720p, 1080p ou 2K, a 24, 30 ou 60 quadros, salva na galeria e pronta para compartilhar.
- Tema claro e escuro.

## Como gerar

Cada envio para a branch `main` roda o GitHub Actions (`.github/workflows/build.yml`), que gera os APKs e o IPA e publica uma nova versão em Releases.

Para rodar no computador (Flutter 3.50 ou mais novo):

```
flutter create --platforms=android,ios --org com.kiwikut --project-name kiwikut_plus .
rm -f test/widget_test.dart
bash tool/prepare_assets.sh
flutter run
```

O primeiro comando cria os arquivos padrão do Flutter que não ficam no repositório. O script baixa as fontes e gera os ícones.

## Licenças

As fontes em `assets/fonts` são do Google Fonts, sob a SIL Open Font License (`assets/fonts/OFL.txt`) ou Apache 2.0. O FFmpeg vem do pacote `ffmpeg_kit_flutter_new_min_gpl`, sob GPL.
