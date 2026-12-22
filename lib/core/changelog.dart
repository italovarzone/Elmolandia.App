/// Log de Atualização (o mais novo primeiro).
class ChangelogEntry {
  final String version, date;
  final List<String> novidades, ajustes, correcoes;
  const ChangelogEntry(this.version, this.date, {this.novidades = const [], this.ajustes = const [], this.correcoes = const []});
}

const List<ChangelogEntry> changelog = [
  ChangelogEntry(
    '0.29.0',
    '2026-11-03',
    novidades: [
      'A Loja ficou com cara de loja de jogo: a moeda de elmoney ganhou desenho próprio (também no quadro do jogador), o saldo aparece em destaque, o Teleporte tem um cartão especial e os pacotes viraram cartas com pilhas de moedas.',
    ],
    ajustes: [],
    correcoes: [],
  ),
  ChangelogEntry(
    '0.28.1',
    '2026-11-02',
    novidades: [],
    ajustes: [],
    correcoes: [
      'Corrigido: depois da nova IA, quem ataca corpo a corpo (como o guerreiro) quase não levava dano. Agora o monstro que já começou o bote aguenta o golpe e ataca, e apanhar sem parar não o deixa mais tonto o tempo todo.',
    ],
  ),
  ChangelogEntry(
    '0.28.0',
    '2026-11-02',
    novidades: [],
    ajustes: [
      'Lança de Gelo do mago mais forte: mais dano e, ao bater, ela estilhaça e deixa lentos (e feridos) todos os monstros em volta.',
    ],
    correcoes: [],
  ),
  ChangelogEntry(
    '0.27.3',
    '2026-11-02',
    novidades: [],
    ajustes: [],
    correcoes: ['Os números de pontos livres nas abas do personagem aparecem inteiros, sem ficarem espremidos.'],
  ),
  ChangelogEntry(
    '0.27.2',
    '2026-11-02',
    novidades: [],
    ajustes: [
      'O botão Ajuda saiu de dentro do jogo e foi para o lado do Wiki (no celular, nas Opções), abrindo uma janela com os controles. O botão Chat saiu da barra: o chat continua no Enter.',
    ],
    correcoes: [],
  ),
  ChangelogEntry(
    '0.27.1',
    '2026-11-02',
    novidades: [],
    ajustes: ['O título e o botão de fechar (X) de todas as janelas ficam presos no alto, mesmo rolando o conteúdo.'],
    correcoes: [],
  ),
  ChangelogEntry(
    '0.27.0',
    '2026-11-02',
    novidades: [],
    ajustes: [
      'Monstros mais naturais: percebem você (com um "!") antes de vir, aceleram e viram com calma, e cada um tem o próprio ritmo.',
      'Os monstros agora preparam o golpe antes de atacar: dá para ver, desviar ou se afastar. Encostar neles andando não tira mais vida.',
      'Morcegos e espíritos rondam você e dão rasantes, em vez de seguir cada passo seu.',
    ],
    correcoes: ['Os números de pontos livres nas abas Atributos e Poderes não ficam mais cortados.'],
  ),
  ChangelogEntry(
    '0.26.0',
    '2026-11-02',
    novidades: [
      'Músicas novas e animadas em todas as regiões, com teclado e saxofone: pop nos Campos, funk na Floresta, jazz no Pântano, tambores na Gruta e no Deserto, festa na Neve e rock no Vulcão.',
    ],
    ajustes: [],
    correcoes: [],
  ),
  ChangelogEntry(
    '0.25.0',
    '2026-11-02',
    novidades: [
      'Página inicial nova: o trio de heróis viaja pelas 7 regiões lutando contra os monstros de cada lugar. Clique nos monstros para bater neles, ou no chão para derrubar um meteoro.',
      'A tela de entrada mostra a mesma jornada: as regiões vão mudando enquanto os heróis enfrentam monstros e chefes.',
    ],
    ajustes: [],
    correcoes: [],
  ),
  ChangelogEntry(
    '0.24.0',
    '2026-11-02',
    novidades: ['O jogo agora se chama Elmolândia! Seu progresso, personagens e elmoneys continuam iguais.'],
    ajustes: [],
    correcoes: [],
  ),
  ChangelogEntry(
    '0.23.3',
    '2026-11-02',
    novidades: [],
    ajustes: ['No celular, as poções foram para baixo, ao lado da esquiva: não cobrem mais o nome do lugar nem as missões.'],
    correcoes: [],
  ),
  ChangelogEntry(
    '0.23.2',
    '2026-11-02',
    novidades: [],
    ajustes: [],
    correcoes: [
      'Menos lagadas na luta, principalmente no celular: os números de dano e os nomes dos poderes agora são reaproveitados em vez de criados a cada golpe.',
    ],
  ),
  ChangelogEntry(
    '0.23.1',
    '2026-11-02',
    novidades: [],
    ajustes: [
      'No celular: botões de poção mais visíveis, e em telas de 120 Hz o jogo roda a 60 quadros, o que esquenta menos o aparelho e evita que ele fique lento.',
    ],
    correcoes: [],
  ),
  ChangelogEntry(
    '0.23.0',
    '2026-11-02',
    novidades: [
      'Loja de elmoneys: compre elmoneys pela LivePix e troque por vantagens permanentes. A primeira é o Teleporte, que leva na hora ao acampamento de qualquer lugar já explorado, pela nova aba Extras do personagem.',
    ],
    ajustes: [
      'No celular: o quadro do jogador não cobre mais os botões, a criação de personagem mostra o herói ao lado das opções, e as janelas cabem melhor na tela deitada.',
      'No celular, Wiki e Faça uma doação ficam nas Opções, e as dicas de teclado viraram dicas de toque.',
    ],
    correcoes: [],
  ),
  ChangelogEntry(
    '0.22.0',
    '2026-11-01',
    novidades: [
      'Agora dá para apoiar o jogo: o botão Faça uma doação abre o pagamento pela LivePix. A doação não dá vantagem dentro do jogo.',
    ],
    ajustes: [],
    correcoes: [],
  ),
  ChangelogEntry(
    '0.21.0',
    '2026-11-01',
    novidades: [
      'Agora todo mundo vê todo mundo lutar: ataques, poderes, flechas, magias e esquivas dos outros jogadores aparecem na sua tela, com som.',
    ],
    ajustes: [],
    correcoes: [],
  ),
  ChangelogEntry(
    '0.20.2',
    '2026-11-01',
    novidades: [],
    ajustes: [],
    correcoes: [
      'Campos de digitar e barras de rolagem das janelas não travam nem voltam sozinhos: o que você digita fica lá enquanto a vida e a mana sobem.',
    ],
  ),
  ChangelogEntry(
    '0.20.1',
    '2026-11-01',
    novidades: [],
    ajustes: ['Quadro do jogador novo: mostra o retrato do seu personagem como ele está vestido, com barras mais legíveis.'],
    correcoes: [],
  ),
  ChangelogEntry(
    '0.20.0',
    '2026-11-01',
    novidades: [
      'Andar novo: as pernas agora têm joelho e pé, com passada de verdade ao andar e correr. O corpo sobe e desce no ritmo dos passos.',
      'Personagens mais detalhados: rosto com nariz e bochecha, orelha, gola e dobras na roupa, e pernas um pouco mais longas. O herói também pisca quando está parado.',
      'Pulo e queda com pose própria, de pernas encolhidas ou abertas.',
    ],
    ajustes: [],
    correcoes: [],
  ),
  ChangelogEntry(
    '0.19.0',
    '2026-11-01',
    novidades: [
      'O jogo agora também está em inglês e espanhol: escolha o idioma na tela de entrada. Tudo muda junto, inclusive a wiki e a página inicial.',
      'Quem usa o navegador em inglês ou espanhol já entra no próprio idioma na primeira visita.',
    ],
    ajustes: [],
    correcoes: [],
  ),
  ChangelogEntry(
    '0.18.2',
    '2026-11-01',
    novidades: [],
    ajustes: ['Log de Atualização mais limpo: só a versão mais nova vem aberta, e as antigas abrem com um clique.'],
    correcoes: [],
  ),
  ChangelogEntry(
    '0.18.1',
    '2026-11-01',
    novidades: [],
    ajustes: ['Preparação para novos idiomas nos bastidores. Nada muda no seu jogo por enquanto.'],
    correcoes: [],
  ),
  ChangelogEntry(
    '0.18.0',
    '2026-11-01',
    novidades: [
      'Mercadão dos Moradores: toda vila tem uma porta para o mesmo salão, com barracas e comerciantes.',
      'Banca dos Jogadores: venda qualquer item da mochila, com o seu preço e estoque, por 7 dias. Vendeu, as moedas chegam mesmo com você fora do jogo; não vendeu, o item volta.',
    ],
    ajustes: [],
    correcoes: [],
  ),
  ChangelogEntry(
    '0.17.1',
    '2026-11-01',
    novidades: [],
    ajustes: ['Sede de Batalha (Guerreiro) ficou bem mais fraca: rouba de 1% a 6% do dano, e cura no máximo 4% da vida por segundo.'],
    correcoes: [],
  ),
  ChangelogEntry(
    '0.17.0',
    '2026-11-01',
    novidades: [
      'Acampamentos novos: cada região tem o próprio jeito de construir, e cada um dos 21 lugares tem um marco só dele, como moinho, caldeirão, forja e torre de gelo.',
      'Mais vida nas vilas: fumaça nas chaminés, luzes, bandeiras, toldos, fogueiras e bichinhos andando.',
    ],
    ajustes: [
      'A Vila do Elmo saiu: depois da trilha, você já chega ao acampamento de Campos Verdes. Quem estava na vila foi levado para lá.',
      'Poções e comida custam o preço base em Campos Verdes.',
    ],
    correcoes: [],
  ),
  ChangelogEntry(
    '0.16.3',
    '2026-10-31',
    novidades: [],
    ajustes: [],
    correcoes: ['A vida não sobe mais escondida enquanto o jogo carrega ao entrar pelo acampamento ou pela vila.'],
  ),
  ChangelogEntry(
    '0.16.2',
    '2026-10-31',
    novidades: [],
    ajustes: [],
    correcoes: ['Sair e entrar no jogo não enche mais a vida e a mana: elas voltam como estavam.'],
  ),
  ChangelogEntry(
    '0.16.1',
    '2026-10-31',
    novidades: [],
    ajustes: ['Página do jogo com cara de jogo: tela no centro, moldura de madeira e paisagem noturna ao fundo.'],
    correcoes: [],
  ),
  ChangelogEntry(
    '0.16.0',
    '2026-10-31',
    novidades: [
      'Novo atributo: Defesa. Cada ponto reduz o dano recebido dos monstros. Use o botão de redistribuir pontos para colocar os que já gastou.',
    ],
    ajustes: [],
    correcoes: [],
  ),
  ChangelogEntry(
    '0.15.0',
    '2026-10-31',
    novidades: ['Clique em outro jogador para ver o perfil: classe, nível, estatísticas, equipamento e poderes.'],
    ajustes: ['Trocas agora só valem entre jogadores que estão no mesmo lugar.'],
    correcoes: [],
  ),
  ChangelogEntry(
    '0.14.0',
    '2026-10-31',
    novidades: [],
    ajustes: [
      'Economia: monstros soltam 40% menos moedas e as missões pagam metade.',
      'Kits 50% mais caros.',
      'Poções e comida custam mais quanto mais longe da vila.',
    ],
    correcoes: [],
  ),
  ChangelogEntry(
    '0.13.0',
    '2026-10-31',
    novidades: [
      'Wiki do jogo: lugares, monstros, itens, kits, classes e poderes, com imagem e onde encontrar cada um. Abra pelo botão Wiki, ao lado de Tela cheia.',
    ],
    ajustes: [],
    correcoes: [],
  ),
  ChangelogEntry(
    '0.12.0',
    '2026-10-31',
    novidades: ['Quando sair uma versão nova, o jogo avisa na hora, com o botão Atualizar. Seu progresso fica salvo.'],
    ajustes: [],
    correcoes: [],
  ),
  ChangelogEntry(
    '0.11.0',
    '2026-10-31',
    novidades: [
      'Missões infinitas: enquanto você fica num lugar, novas missões vão aparecendo.',
      'Tipos novos: caçada dupla, limpeza, moedas, chefe, mensageiro e "sem um arranhão".',
      'Dá para aceitar a missão direto no aviso, ou dispensar as que não quiser.',
    ],
    ajustes: ['As missões da lista antiga saíram: as que estavam ativas foram encerradas, e as já entregues seguem na sua contagem.'],
    correcoes: [],
  ),
  ChangelogEntry(
    '0.10.1',
    '2026-10-31',
    novidades: [],
    ajustes: [
      'Flecha Perfurante pelo teclado agora vai onde o mouse está, grudando no monstro sob a mira.',
      'Monstros descem das plataformas para alcançar quem está mais abaixo.',
    ],
    correcoes: ['Movimento mais nítido: o personagem não treme mais contra o fundo ao andar, e os monstros andam sem engasgar.'],
  ),
  ChangelogEntry(
    '0.10.0',
    '2026-10-31',
    novidades: [
      'Log de Atualização: toda versão nova aparece aqui quando você entra no jogo. Clique na versão, no canto da tela, para rever.',
      'Missão cumprida agora avisa na lateral da tela, com o botão Receber recompensa.',
      'As missões mostram a imagem do monstro e do item que você precisa.',
      'Amigo online também avisa na lateral, com atalho para a central de amigos.',
      'Portais novos: arco de pedra com runas e um redemoinho de energia.',
      'Monstros redesenhados para combinar com o nome: besouro, morcego, cogumelo, lobo, esqueleto, espírito, aranha e golem.',
      'Itens largados no chão, central de amigos e trocas com moedas entre jogadores.',
      'Músicas por região, sons de ambiente e volumes separados nas opções.',
      'Trilha do Aprendiz para quem está começando, e conversas com os moradores na primeira visita.',
    ],
    ajustes: [
      'Os lugares agora se chamam só pelo nome (Campos Verdes, Bosque Sereno...), sem numeração.',
      'Monstros sempre ofensivos: perseguem pelo chão todo, saltam e atacam quando você está por perto.',
      'O jogo fica mais difícil a cada lugar, com menos experiência, menos moedas e drops mais raros.',
      'Equipamentos bem mais caros, e materiais valem mais no mercado.',
      'Corrida mais lenta e esquiva com recarga maior.',
      'Botões e janelas com um visual só, no estilo da tela de login.',
      'A habilidade da tecla K passou para a tecla C, e toda interação usa a tecla E.',
    ],
    correcoes: [
      'Monstros não congelam mais quando um jogador minimiza ou troca de aba.',
      'O bestiário não abre e fecha mais sozinho.',
      'As teclas 1 e 2 funcionam nos campos de troca e das outras janelas.',
      'Monstro não para mais de atacar quem está na ponta da plataforma.',
    ],
  ),
];

String get currentVersion => changelog.first.version;
