<p align="center">
  <img src="docs/images/icon.png" width="88" height="88" alt="">
</p>

<h1 align="center">Foliore for Kindle</h1>

<p align="center">
  <strong>Your Kindle, part of your library.</strong><br>
  A reading app for jailbroken Kindles, in step with your own Foliore.
</p>

<p align="center">
  <img src="https://img.shields.io/badge/Kindle-jailbroken%2C%205.16.3%2B-684216" alt="For jailbroken Kindles on firmware 5.16.3 or later">
  <img src="https://img.shields.io/badge/KOReader-v2026.07.2-684216" alt="Built on KOReader v2026.07.2">
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-GPL--3.0-684216" alt="License: GPL-3.0"></a>
</p>

<p align="center">
  <a href="https://foliore.johankrs.com/en/">Website</a> ·
  <a href="docs/INSTALL.md">Install</a> ·
  <a href="https://github.com/JohanKRS/foliore-web">Foliore Web</a> ·
  <a href="#português">Leia em português</a>
</p>

<p align="center">
  <img src="docs/images/hero-en.webp" width="680" alt="Foliore for Kindle: the library with its covers on a Kindle, and a book open with a word’s definition">
</p>

Any Kindle already gets books from [Foliore](https://github.com/JohanKRS/foliore-web) through Send to Kindle, Amazon’s service, with no jailbreak. On a jailbroken Kindle, Foliore for Kindle goes beyond what the Kindle does by itself: it opens your EPUBs as they are, with no conversion, with the covers, details, series and ratings you gave them in Foliore. Your place goes both ways, even if you read with Wi-Fi off: start a chapter on the Kindle at night and carry on on your phone the next day, on the same page.

It opens as an app of its own, built on [KOReader](https://github.com/koreader/koreader), with Foliore’s look on top. The rest of the Kindle stays as it was: Foliore lives in a folder of its own, and **Back to the Kindle**, in its Settings, takes you home to Amazon’s screens whenever you like.

> **Status:** new and growing. Read [Use it at your own risk](#use-it-at-your-own-risk) before you install it.

## What it does

### The library, as you made it

The covers in a grid, in colour on a Kindle Colorsoft and in shades of grey on the others, with search, filters, sorting and, if you like, each series in a stack. A book’s page has its cover, its About text and its stars. Mark a book read, unread or abandoned on the Kindle, and the web knows it too.

### A reader that remembers

Tap **Read** and the book opens where you stopped, on whichever device you read last. Text size, font, spacing, margins and theme are yours to choose, and the contents, bookmarks and search are a tap away.

- **Hold a finger on a word** to see what it means. The dictionaries come from your Foliore server, in the languages it has, and stay on the Kindle, so they work offline too.
- **Ask the AI** about the book, a passage or your whole library, when your account has an AI key. **Up to where I am** keeps it from spoiling what comes next.

<p align="center">
  <img src="docs/images/book-en.webp" width="680" alt="A book’s page in Foliore for Kindle, with its cover and stars, and the Statistics with the books being read">
</p>

### Everything in step with the web

- **Statistics** count the pages you read on the Kindle as well: the books of each year, your reading rhythm, ratings, authors and more.
- **Your place, ratings, books read or abandoned and reading time** go to your Foliore whenever the Kindle is online, and the changes made on the web come back.
- **The AI’s ideas wait for you.** What it suggests for the library is kept as changes to apply on the web; the Kindle changes no book on its own.

### Easy on the eyes and on the Kindle

- Larger and heavier text for the whole app, in Settings, and the light and warm light at hand. The battery is always in sight.
- **Battery** in Settings: the use of each day and week, split between the light, the Wi-Fi, the time in use and the sleep, and whether it is draining more than it should. Its log, battery.csv in the foliore folder, can be read over USB.
- The sleep screen can show the cover of the book you are reading, with how far you are.
- It signs in with a six-digit code from your Foliore and keeps a token of its own, never your password. Disconnect it on the web and it erases its copy of the library.
- It lives only in the Kindle’s user storage, with its own KOReader. A KOReader you already have is left alone.
- It speaks the eight languages of Foliore, following your account.
- It updates itself from the releases here, in the background, and goes back by itself if a new version does not start.

## Requirements

- A jailbroken Kindle on firmware 5.16.3 or later that runs scriptlets (see
  [kindlemodding.org](https://kindlemodding.org/)). This project doesn’t teach
  jailbreaking.
- Your [Foliore](https://github.com/JohanKRS/foliore-web), on an HTTPS address
  with a valid certificate.
- A computer and the Kindle’s USB cable.

## Installing

1. Download the ZIP from [Releases](https://github.com/JohanKRS/foliore-kindle/releases)
   and unzip it: inside are a folder, `foliore`, and a file, `Foliore.sh`.
2. Connect the Kindle to the computer and copy its `documents` folder somewhere
   safe.
3. Copy `foliore` to the Kindle’s root, beside `documents`, and only the file
   `Foliore.sh` into `documents`.
4. Eject the Kindle and look for Foliore in the Library, with its cover. Tap it.
   After the cable, the Kindle indexes its files again, and Foliore can take a few
   seconds to show up.
5. With Wi-Fi on, type your Foliore’s address and the code from
   **Settings › Devices › Connect a device** on the web (or your user name and
   password, once).
6. The first sync brings the covers, then the books, which can be read as soon as
   they arrive, and then the dictionaries.

Foliore updates itself: once a day, after a sync, it downloads the new release in
the background, and the library shows **Update**. By hand, copy the new `foliore`
folder over the old one; after you eject the Kindle, Foliore can again take a few
seconds to come back to the Library. To remove it, delete `documents/Foliore.sh` and the
`foliore` folder. The [install guide](docs/INSTALL.md)
has the details, development builds, and what to do if something goes wrong;
[docs/DEVELOPMENT.md](docs/DEVELOPMENT.md) explains how to run it on a computer.

## Use it at your own risk

Jailbreaking a Kindle and running software Amazon did not make is something you
choose to do on your own device, and it may void its warranty. This app is meant to
live only in the Kindle's user storage, as KOReader does, and to change none of the
Kindle's system files. Even so:

- **It comes with no warranty of any kind.** As the GPL-3.0 says (sections 15 and 16),
  it is provided "as is", and nobody who wrote or shares it is liable for any damage
  it causes: a Kindle that stops starting ("bricked"), lost books, notes, highlights
  or reading positions, a firmware update that no longer works, or anything else.
- Keep a backup of your Kindle's documents before you install it, and keep your
  books in Foliore, which is where this app copies them from.
- Amazon may change the Kindle's software at any time in ways that stop this app, or
  the jailbreak, from working.

If you are not comfortable with that, do not install it.

## Licenses

Foliore for Kindle is free software under the GNU General Public License, version 3
([LICENSE](LICENSE)), like the rest of Foliore. The release zip has a copy of it in
the plugin's folder.

The zip also carries other people's work, each under its own license:

- **[KOReader](https://github.com/koreader/koreader)**, in `foliore/koreader/`, under
  the GNU Affero General Public License, version 3. It is KOReader's own build for
  the Kindle, version v2026.07.2 as published at ota.koreader.rocks, unchanged;
  Foliore's plugin and patch are added beside it, in `plugins/` and `patches/`. Its
  source code for that version is at
  [github.com/koreader/koreader/tree/v2026.07.2](https://github.com/koreader/koreader/tree/v2026.07.2).
  Its license is in `foliore/koreader/COPYING`, and the libraries and fonts it ships
  (among them the Noto and Droid Sans Mono fonts Foliore uses) keep theirs in its
  folders.
- **[Cormorant Garamond](https://github.com/CatharsisFonts/Cormorant)**, by the
  Cormorant Project Authors, under the SIL Open Font License 1.1
  ([fonts/OFL.txt](foliore.koplugin/fonts/OFL.txt)).
- **[Noto Sans and Noto Serif](https://github.com/notofonts/latin-greek-cyrillic)** Medium
  and SemiBold, for the heavier text weights, by the Noto Project Authors, under the
  SIL Open Font License 1.1 ([fonts/Noto-OFL.txt](foliore.koplugin/fonts/Noto-OFL.txt)).
- **[Material Icons](https://github.com/google/material-design-icons)**, by Google,
  under the Apache License 2.0 ([icons/NOTICE](foliore.koplugin/icons/NOTICE),
  [icons/LICENSE-2.0.txt](foliore.koplugin/icons/LICENSE-2.0.txt)).

The dictionaries are not in the zip: each Kindle takes them from its own Foliore
server, which downloads those its administrator adds. They are
**[Wiktionary](https://www.wiktionary.org/)**'s, by its contributors, under the
Creative Commons Attribution-ShareAlike 4.0 license
([CC BY-SA 4.0](https://creativecommons.org/licenses/by-sa/4.0/)), built as StarDict
dictionaries by **[xxyzz/wiktionary_stardict](https://github.com/xxyzz/wiktionary_stardict)**
(GPL-3.0-or-later) and repacked unchanged on Foliore Web's `dictionaries` release.

The app shows these licenses in Settings › About › Licenses and acknowledgements.

Foliore is an independent project. It is not affiliated with, endorsed by or
sponsored by Amazon, nor by the KOReader project. Kindle is a trademark of
Amazon.com, Inc. or its affiliates.

## Acknowledgements

- [KOReader](https://koreader.rocks/) and everyone who builds it: the reader, the
  e-ink drawing and the Kindle support this app stands on.
- [KindleModding](https://github.com/KindleModding) and
  [kindlemodding.org](https://kindlemodding.org/): the jailbreaks (WinterBreak,
  AdBreak and the ones before them), the hotfix that lets the Kindle run scriptlets,
  and the guides that make installing any of this possible.
- The Kindle developers of the [MobileRead forums](https://www.mobileread.com/forums/),
  whose years of work on the Kindle's insides all of the above builds on.
- The Cormorant project, for the type of the titles, and Google, for Material Icons.
- Wiktionary's contributors, for the definitions, and
  [xxyzz](https://github.com/xxyzz/wiktionary_stardict), for building them into
  dictionaries KOReader reads.

---

## Português

<p align="center">
  <strong>O seu Kindle, parte da biblioteca.</strong><br>
  Um app de leitura para Kindles com jailbreak, em sintonia com o seu Foliore.
</p>

<p align="center">
  <a href="https://foliore.johankrs.com/">Site</a> ·
  <a href="docs/INSTALL.md">Instalar (em inglês)</a> ·
  <a href="https://github.com/JohanKRS/foliore-web">Foliore Web</a>
</p>

<p align="center">
  <img src="docs/images/hero-pt.webp" width="680" alt="O Foliore para Kindle: a biblioteca com as capas num Kindle, e um livro aberto com a definição de uma palavra">
</p>

Qualquer Kindle já recebe os livros do [Foliore](https://github.com/JohanKRS/foliore-web) pelo Enviar para o Kindle, o serviço da Amazon, sem jailbreak. Num Kindle com jailbreak, o Foliore para Kindle vai além do que o Kindle faz sozinho: abre os seus EPUBs como eles são, sem conversão, com as capas, os dados, as séries e as notas que você deu no Foliore. O ponto de leitura vai e volta, mesmo se você lê com o Wi-Fi desligado: comece um capítulo no Kindle à noite e continue no celular no dia seguinte, na mesma página.

Ele abre como um app próprio, feito sobre o [KOReader](https://github.com/koreader/koreader), com a cara do Foliore. O resto do Kindle fica como estava: o Foliore mora numa pasta só dele, e **Voltar ao Kindle**, nas Configurações do app, leva de volta às telas da Amazon quando você quiser.

> **Situação:** novo e crescendo. Leia [Use por sua conta e risco](#use-por-sua-conta-e-risco) antes de instalar.

### O que ele faz

#### A biblioteca do seu jeito

As capas em grade, coloridas no Kindle Colorsoft e em tons de cinza nos outros, com busca, filtros, ordem e, se você quiser, cada série numa pilha. A página do livro tem a capa, o Sobre e as estrelas. Marque um livro como lido, não lido ou abandonado no Kindle, e a web fica sabendo.

#### Um leitor que lembra

Toque em **Ler** e o livro abre onde você parou, em qualquer aparelho que tenha lido por último. Tamanho do texto, fonte, espaçamento, margens e tema ficam do seu gosto, e o sumário, os marcadores e a busca estão a um toque.

- **Segure o dedo numa palavra** para ver o significado. Os dicionários vêm do seu servidor do Foliore, nos idiomas que ele tem, e ficam no Kindle, então funcionam sem internet também.
- **Pergunte à IA** sobre o livro, um trecho ou a biblioteca inteira, quando a sua conta tem uma chave de IA. **Até onde li** não deixa ela estragar o que vem depois.

<p align="center">
  <img src="docs/images/book-pt.webp" width="680" alt="A página de um livro no Foliore para Kindle, com a capa e as estrelas, e as Estatísticas com os livros em leitura">
</p>

#### Tudo em sintonia com a web

- **As Estatísticas** contam também as páginas lidas no Kindle: os livros de cada ano, o seu ritmo de leitura, notas, autores e mais.
- **O ponto de leitura, as notas, os livros lidos ou abandonados e o tempo de leitura** vão para o seu Foliore sempre que o Kindle está online, e o que muda na web volta.
- **As ideias da IA esperam por você.** O que ela sugere para a biblioteca fica como mudanças para aplicar na web; o Kindle não muda nenhum livro sozinho.

#### Leve para os olhos e para o Kindle

- Texto maior e mais forte no app inteiro, nas Configurações, e a luz e a luz quente à mão. A bateria fica sempre à vista.
- **Bateria** nas Configurações: o uso de cada dia e semana, dividido entre a luz, o Wi-Fi, o tempo em uso e o descanso, e se ela está gastando mais do que deveria. O registro, battery.csv na pasta foliore, pode ser lido pelo cabo USB.
- A tela de descanso pode mostrar a capa do livro que você está lendo, com o quanto já leu.
- Ele entra com um código de seis dígitos do seu Foliore e guarda um token próprio, nunca a sua senha. Desconecte na web e ele apaga a cópia da biblioteca.
- Ele fica só no armazenamento do usuário do Kindle, com o próprio KOReader. Um KOReader que você já tenha fica intocado.
- Ele fala os oito idiomas do Foliore, seguindo a sua conta.
- Ele se atualiza sozinho pelos releases daqui, em segundo plano, e volta sozinho para a versão anterior se a nova não abrir.

### Do que você precisa

- Um Kindle com jailbreak, no firmware 5.16.3 ou mais novo, rodando scriptlets (veja o
  [kindlemodding.org](https://kindlemodding.org/)). Este projeto não ensina o jailbreak.
- O seu [Foliore](https://github.com/JohanKRS/foliore-web), num endereço com HTTPS e um
  certificado válido.
- Um computador e o cabo USB do Kindle.

### Instalação

1. Baixe o ZIP em [Releases](https://github.com/JohanKRS/foliore-kindle/releases) e
   descompacte: dentro há uma pasta, `foliore`, e um arquivo, `Foliore.sh`.
2. Ligue o Kindle no computador e copie a pasta `documents` dele para um lugar seguro.
3. Copie a pasta `foliore` para a raiz do Kindle, ao lado de `documents`, e só o arquivo
   `Foliore.sh` para dentro de `documents`.
4. Ejete o Kindle e procure o Foliore na Biblioteca, com a capa dele. Toque para abrir.
   Depois do cabo, o Kindle indexa os arquivos de novo, e o Foliore pode levar alguns
   segundos para aparecer.
5. Com o Wi-Fi ligado, digite o endereço do seu Foliore e o código de
   **Configurações › Aparelhos › Conectar um aparelho** na web (ou o usuário e a senha,
   uma vez).
6. A primeira sincronização traz as capas, depois os livros, que já podem ser lidos assim
   que chegam, e por fim os dicionários.

O Foliore se atualiza sozinho: uma vez por dia, depois de sincronizar, ele baixa o
release novo em segundo plano, e a biblioteca mostra **Atualizar**. À mão, copie a
pasta `foliore` nova por cima da antiga; depois de ejetar o Kindle, o Foliore pode
levar de novo alguns segundos para voltar à Biblioteca. Para remover, apague `documents/Foliore.sh`
e a pasta `foliore`. O [guia de instalação](docs/INSTALL.md), em
inglês, tem os detalhes e o que fazer se algo der errado.

### Use por sua conta e risco

Fazer o jailbreak de um Kindle e rodar um software que a Amazon não fez é uma escolha sua,
no seu aparelho, e pode anular a garantia dele. Este app foi feito para morar só no
armazenamento do usuário do Kindle, como o KOReader, e não mudar nenhum arquivo de sistema
do Kindle. Mesmo assim:

- **Ele vem sem garantia nenhuma.** Como diz a GPL-3.0 (seções 15 e 16), ele é fornecido
  "no estado em que se encontra", e ninguém que o escreveu ou compartilha responde por
  qualquer dano que ele cause: um Kindle que não liga mais ("brickado"), livros, notas,
  destaques ou pontos de leitura perdidos, uma atualização de firmware que não funciona
  mais, ou qualquer outra coisa.
- Faça um backup dos documentos do Kindle antes de instalar, e mantenha os seus livros no
  Foliore, que é de onde este app os copia.
- A Amazon pode mudar o software do Kindle a qualquer momento de um jeito que faça este
  app, ou o jailbreak, parar de funcionar.

Se você não se sente à vontade com isso, não instale.

### Licenças e agradecimentos

O Foliore para Kindle é software livre sob a GNU General Public License, versão 3
([LICENSE](LICENSE)), como o resto do Foliore. O ZIP também leva o trabalho de outras
pessoas, cada um com a própria licença: o [KOReader](https://github.com/koreader/koreader)
(AGPL-3.0), a Cormorant Garamond, a Noto Sans e a Noto Serif (SIL Open Font License 1.1) e os Material
Icons (Apache 2.0). Os dicionários não vêm no ZIP: cada Kindle recebe os do próprio servidor
do Foliore, e eles são do [Wikcionário](https://www.wiktionary.org/), pelos seus
colaboradores (CC BY-SA 4.0), montados pelo
[xxyzz/wiktionary_stardict](https://github.com/xxyzz/wiktionary_stardict). Os detalhes estão
em [Licenses](#licenses), e o app mostra todas em Configurações › Sobre › Licenças e
agradecimentos.

Obrigado ao [KOReader](https://koreader.rocks/) e a todos que o constroem, ao
[KindleModding](https://github.com/KindleModding) e ao
[kindlemodding.org](https://kindlemodding.org/), pelos jailbreaks, pelo hotfix e pelos
guias, aos desenvolvedores do [MobileRead](https://www.mobileread.com/forums/), ao projeto
Cormorant, ao Google, aos colaboradores do Wikcionário e ao xxyzz.

O Foliore é um projeto independente, sem ligação com a Amazon nem com o projeto KOReader.
Kindle é uma marca registrada da Amazon.com, Inc. ou de suas afiliadas.
