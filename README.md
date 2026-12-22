# Elmolandia

Versão para celular de **Elmos Lendários**, o RPG de ação 2D em pixel art, feita em **Godot 4.6** (pasta [`godot/`](godot)) a partir das regras do jogo web (Phaser + TypeScript).

A versão anterior, em Flutter/Flame, continua no repositório (`lib/`) como referência e não recebe mais novidades.

## Projeto Godot

```
godot/
  src/core/   configurações, tabelas do jogo e estado do personagem (save igual ao da web)
  src/game/   mundo, física, herói, monstros, efeitos, vila
  src/ui/     telas, HUD, controles de toque e janelas
  src/net/    API REST, modo offline e tempo real (WebSocket)
  data/ art/ audio/   tabelas, desenhos e sons exportados do jogo web (tools/exportar.*)
  tools/      testes
```

Abrir: importe `godot/project.godot` no Godot 4.6. Gerar o APK (com os modelos de exportação Android instalados):

```bash
godot --path godot --headless --export-release Android elmolandia.apk
```

Testes (dentro de `godot/`):

```bash
godot --headless -s tools/teste.gd                    # regras iguais às da web
godot --headless res://tools/zonas.tscn -- 0 1        # joga em todas as 128 zonas
```

`tools/online.tscn` liga dois jogadores a um servidor (conta, chat, amizade, troca, banca, item no chão, save).

Cada capacete é um herói diferente: **Guerreiro**, **Arqueiro** e **Mago**, com 21 fases (6 áreas cada), 5 chefes, 15 poderes, atributos, equipamentos em kits, inventário, banco, loja, bestiário e multijogador com chat.

## O que mudou em relação à versão web

- **Controles de toque**: analógico à esquerda; atacar (segure para continuar), pular, esquiva e os poderes **K · R · F** à direita; atalhos de item **1 · 2** no rodapé. Perto de portais e mercadores aparece um botão de interação.
- **Mira automática** em todos os ataques e poderes (no celular não há mouse).
- **Modo offline**: crie heróis e jogue sem servidor; o progresso fica salvo no aparelho.
- **Modo online**: informe o endereço do servidor do Elmos Lendários na tela de login. O formato do save e o protocolo do WebSocket são os mesmos da versão web, então o mesmo personagem pode ser jogado no navegador e no celular.
- **Tela deitada, tela cheia e tela sempre acesa** durante o jogo. O jogo salva sozinho quando o app vai para segundo plano.
- A largura visível acompanha a proporção da tela (a altura lógica é sempre 540), sem faixas pretas em celulares compridos.
- Painéis (inventário, equipamento, atributos, poderes, bestiário, loja, banco e portal) pensados para toque: tocar seleciona, botões grandes, sem arrastar.
- Teclado físico continua funcionando (útil no navegador e em tablets com teclado).

## Versão Flutter (anterior)

```
lib/
  core/   regras do jogo (classes, fases, monstros, poderes, itens, equipamentos, save)
  art/    toda a arte gerada em código (personagens, monstros, cenários, itens)
  game/   motor (física, câmera, animações), herói, inimigos e o mundo (Flame)
  net/    API REST, modo offline e tempo real (WebSocket)
  ui/     telas, HUD, controles de toque e painéis
test/     testes de paridade com a versão web (gerador aleatório, fases, poderes...)
```

Bibliotecas: `flame` (laço do jogo), `http`, `web_socket_channel`, `shared_preferences` (save local) e `wakelock_plus` (tela acesa).

### Rodando a versão Flutter

```bash
flutter pub get
flutter run
```

Gerar o APK:

```bash
flutter build apk --release
```

O GitHub Actions só confere o código (análise e testes); o APK não fica guardado no GitHub.

## Servidor

O modo online usa o servidor do projeto web (Node + MongoDB). No emulador Android, `10.0.2.2:3001` aponta para o computador. Em um celular, use o IP da máquina na rede local (ex.: `192.168.0.10:3001`) ou o domínio onde o servidor está publicado.
