# Elmolandia

Versão para celular de **Elmos Lendários**, o RPG de ação 2D em pixel art, feita em **Godot 4.6** (pasta [`godot/`](godot)) a partir das regras do jogo web (Phaser + TypeScript).

A versão anterior, em Flutter/Flame, continua no repositório (`lib/`) como referência e não recebe mais novidades.

## Projeto Godot

```
godot/
  src/core/   configurações, tabelas do jogo e estado do personagem (save igual ao da web)
  src/game/   mundo, física, herói, monstros, efeitos, vila
  src/ui/     telas, HUD, controles de toque e janelas
  src/net/    API REST e tempo real (WebSocket), sempre no servidor do jogo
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
godot --headless res://tools/zonas.tscn -- 0 1        # joga em todas as zonas
godot --headless res://tools/escala.tscn -- 0 6        # o mago sobe sozinho até o portal (partes 0 a 5)
godot res://tools/bichos.tscn -- pasta fase_5_6:chefe # fotografa os monstros em ação
```

Mapas e ambientação das fases vêm do jogo web: `node tools/cenario.cjs <pasta do elmos-lendarios>` (precisa do Playwright).

Com janela (precisam de vídeo):

| Cena | O que confere |
| --- | --- |
| `tools/tela.tscn` | telas e controles, com toques simulados |
| `tools/ajudas.tscn` | mira, ataque e poção automáticos, pontos, equipamento e cartão da missão |
| `tools/novas.tscn` | telas do herói, das missões e do mapa, e "Vender sobras" |
| `tools/comeco.tscn` | o começo de quem nunca jogou: conta, classe, visual, tutorial inteiro e chegada ao acampamento |
| `tools/mapa.py` | monta as paisagens do mapa (`art/mapa_*.webp`) com as camadas do cenário |
| `tools/premio.tscn` | prêmio diário, missões rápidas e festas, num servidor de verdade |
| `tools/longe.tscn` | vila, loja, herói e mapa de quem passou do nível 100 |
| `tools/exportar.ts` + `tools/acrescentar.py` | trazem da versão web só os cenários e dados que faltam |
| `tools/sons.ts` + `tools/sons.js` | gravam a música e os sons das regiões que a web toca na hora |
| `tools/bau.py` | desenha o baú das recompensas |
| `tools/avisos.tscn` | avisos de missão (aceitar e receber uma vez só), perda de conexão, ajuste de resolução |
| `tools/online.tscn` | dois jogadores num servidor: conta, chat, amizade, troca, banca, item no chão, save |
| `tools/queda.tscn` | a rede cai e volta no meio da partida |
| `tools/ritmo.tscn` | tempo por quadro e quantidade de desenhos |

A variável `ELMO_SERVIDOR` troca o endereço do servidor, só na versão de desenvolvimento.

Cada capacete é um herói diferente: **Guerreiro**, **Arqueiro** e **Mago**, com 48 fases (6 áreas cada) em 16 regiões, até o nível 1000, 14 chefes, 15 poderes, atributos, equipamentos em kits, inventário, banco, loja, bestiário e multijogador com chat.

## O que mudou em relação à versão web

- **Controles de toque**: analógico à esquerda; atacar (segure para continuar), pular, esquiva e os poderes **K · R · F** à direita; atalhos de item **1 · 2** no rodapé. Perto de portais e mercadores aparece um botão de interação.
- **Mira automática** em todos os ataques e poderes (no celular não há mouse).
- **Sempre online**: o endereço do servidor é fixo (`SERVER` em `godot/src/net/api.gd`). Se a conexão cair, a partida para e volta sozinha quando o servidor responder. O save e o protocolo são os mesmos da versão web: o mesmo personagem serve no navegador e no celular.
- **Resolução automática**: o mundo é desenhado numa resolução que se ajusta para acompanhar a tela (60, 90 ou 120 Hz); a interface é sempre nítida (`godot/src/game/pace.gd`).
- **Ajudas de celular**: o herói se vira para o monstro mais perto, ataca sozinho e usa a poção do atalho com a vida baixa (os dois últimos desligam em Opções). "Melhorar tudo" gasta os pontos conforme a classe (`PLAN` em `godot/src/core/state.gd`), "Equipar melhor" veste as melhores peças da mochila, e o cartão da missão mostra o progresso e o lado para onde ir (`godot/src/game/guide.gd`).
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

O aplicativo usa o servidor do projeto web em `https://elmoslendario.retrovers.com.br`. Para instalar ou consertar o servidor numa VPS Linux:

```bash
curl -fsSL https://raw.githubusercontent.com/italovarzone/Elmolandia.App/main/servidor/instalar.sh -o instalar.sh
```

```bash
sudo bash instalar.sh
```

O script mantém o `.env` que já existir, pergunta só o que faltar (endereço do MongoDB e chave de leitura das imagens), sobe os containers, configura o nginx com HTTPS sem mexer nos outros sites e testa tudo no fim. `sudo bash instalar.sh --diagnostico` só olha, sem mudar nada. `sudo bash instalar.sh --loja` liga a Loja de elmoneys: pede as credenciais da LivePix no próprio console e só começa a vender se a LivePix aceitar uma cobrança de teste. Sem isso, o botão da Loja não aparece nem no aplicativo nem no navegador.
