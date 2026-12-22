/* =====================================================================
   DADOS DO SITE DA ATLÉTICA
   ---------------------------------------------------------------------
   Este é o ÚNICO arquivo que você precisa mexer para mudar produtos,
   preços, estoques, ingressos e planos de sócio.

   Regras simples:
   - Mude só o que está entre aspas "..." ou os números.
   - Preço e custo são em reais, com PONTO no lugar da vírgula: 89.90
   - "precoSocio" (opcional em ingressos e produtos): valor com desconto
     para quem é Sócio Croco.
   - estoque: quantas unidades existem. 0 = esgotado.
     null = sem limite (usado nos planos de sócio e itens sob encomenda).
   - Cada item fica entre { } e termina com uma vírgula. Vírgula
     sobrando no fim não tem problema; faltando, o site quebra.
   - "id" é o nome interno do item: sem espaço nem acento, e não pode
     repetir. Não mude o id de um item que já está à venda.
   - "foto": caminho de uma foto dentro da pasta fotos/, por exemplo
     "fotos/camisa-2027.jpg". Deixe null para mostrar uma etiqueta com o nome do item.
   - "desenho" (tipo do item, aparece quando não há foto): card, ticket, shirt, sweater,
     pants, shorts, skirt, top, body, mug, band, bag, pouch, bandana, pin, kit.
   - "custo" só aparece para a diretoria (para calcular o lucro).
   - Roupas: use "tamanhos" no lugar de "estoque", com a quantidade de
     cada tamanho, por exemplo  tamanhos: { P: 5, M: 8, G: 8, GG: 4 }
     O estoque total é a soma. Tamanho com 0 aparece riscado na loja.
   - "categoria" (só nos produtos): "vestimentas", "acessorios" ou "produtos".
   - "genero" (só em vestimentas): "masculino", "feminino" ou "unissex"
     (unissex aparece nas duas abas).
   - Ingressos: "data" no formato "AAAA-MM-DD" (ex.: "2027-03-13"),
     "hora", "local" e "loteTotal" (total do lote para calcular a
     porcentagem restante) aparecem no passe. Lote com estoque 0 sai da loja.

   Depois de salvar, o site atualiza sozinho em 1 ou 2 minutos.
   ===================================================================== */

window.DADOS = {

  // Minutos que os itens ficam reservados enquanto a pessoa paga o Pix
  reservaMinutos: 15,

  // ------------------------------------------------------------------
  // PLANOS DE SÓCIO
  // ------------------------------------------------------------------
  planosSocio: [
    {
      id: "socio-sem",
      nome: "Sócio Croco semestral",
      descricao: "Vale por 2027/1.",
      preco: 60,
      beneficios: ["Desconto nos ingressos", "Prioridade nos lotes", "Desconto na Crocs Store"],
      foto: null, desenho: "card"
    },
    {
      id: "socio-anual",
      nome: "Sócio Croco anual",
      descricao: "Vale por 2027/1 e 2027/2.",
      preco: 100,
      beneficios: ["Tudo do semestral", "Kit de boas-vindas", "Preço especial na Copa Med"],
      foto: null, desenho: "card"
    },
  ],

  // ------------------------------------------------------------------
  // INGRESSOS (eventos e lotes)
  // Para abrir um lote novo, copie um bloco { ... }, mude o id e o nome.
  // ------------------------------------------------------------------
  ingressos: [
    // EXEMPLO: datas, horários e locais abaixo são inventados até a diretoria confirmar
    { id: "ing-calourada", nome: "Calourada 2027/1 · 1º lote", descricao: "Festa de boas-vindas aos calouros.", data: "2027-03-13", hora: "22h", local: "Local a confirmar", preco: 40, precoSocio: 25, custo: 12, estoque: 4,   loteTotal: 80,  foto: null, desenho: "ticket" },
    { id: "ing-croco",     nome: "Croco Pass · Copa Crocodilo", descricao: "Torcida dos jogos e o pós da Copa.",  data: "2027-09-25", hora: "9h",  local: "Oasis Sand Sports", preco: 20, precoSocio: 10, custo: 5,  estoque: 120, loteTotal: 200, foto: null, desenho: "ticket" },
    { id: "ing-pre",       nome: "Calourada 2027/1 · pré-venda", descricao: "Lote promocional encerrado.",        data: "2027-03-13", hora: "22h", local: "Local a confirmar", preco: 30, precoSocio: 20, custo: 12, estoque: 0,   loteTotal: 50,  foto: null, desenho: "ticket" },
  ],

  // ------------------------------------------------------------------
  // COLEÇÕES (SOB ENCOMENDA · QUANTIDADE ILIMITADA)
  // ------------------------------------------------------------------
  colecoes: [
    {
      id: "colecao-2027",
      titulo: "Coleção Oficial · Sob Encomenda",
      subtitulo: "Sob encomenda · Quantidade ilimitada",
      descricao: "Peças oficiais da Atlética produzidas sob pedido. Escolha seu tamanho sem risco de esgotar — a retirada é liberada nos plantões assim que o lote chegar da confecção.",
      capa: "assets/aistudio/DSC_2100_a12c4345.jpg",
      prazo: "Produção sob demanda · Retirada nos plantões após chegada do lote"
    },
  ],

  // ------------------------------------------------------------------
  // PRODUTOS DA LOJA
  // tipoVenda: "encomenda" (coleção, ilimitado) ou "estoque" (pronta entrega)
  // ------------------------------------------------------------------
  produtos: [
    // COLEÇÃO OFICIAL (Sob encomenda · quantidade ilimitada)
    { id: "c27-top-faixa",       nome: "Top faixa de amarração no moline",     descricao: "Medida 3,70 × 20 cm, tecido moline com amarração versátil.",              categoria: "vestimentas", genero: "feminino", tipoVenda: "encomenda", colecao: "colecao-2027", preco: 95,    custo: 72.90,  estoque: null, foto: null, desenho: "top" },
    { id: "c27-saia",            nome: "Saia de suplex com cauda no tule",     descricao: "Tecido suplex com detalhe em cauda no tule.",                             categoria: "vestimentas", genero: "feminino", tipoVenda: "encomenda", colecao: "colecao-2027", preco: 105,   custo: 79.90,  tamanhosDisp: ["P","M","G","GG","XG"], estoque: null, foto: null, desenho: "skirt" },
    { id: "c27-calca-sarja",     nome: "Calça cargo na sarja com dois bolsos", descricao: "Modelagem cargo em sarja resistente com dois bolsos.",                    categoria: "vestimentas", genero: "unissex",  tipoVenda: "encomenda", colecao: "colecao-2027", preco: 230,   custo: 189.90, tamanhosDisp: ["P","M","G","GG","XG"], estoque: null, foto: null, desenho: "pants" },
    { id: "c27-top-tube",        nome: "Top tube no suplex",                   descricao: "Modelo tomara que caia em suplex com ótimo caimento.",                    categoria: "vestimentas", genero: "feminino", tipoVenda: "encomenda", colecao: "colecao-2027", preco: 80,    custo: 59.90,  tamanhosDisp: ["P","M","G","GG","XG"], estoque: null, foto: null, desenho: "top" },
    { id: "c27-body",            nome: "Body no suplex",                       descricao: "Body feminino em suplex confortável.",                                    categoria: "vestimentas", genero: "feminino", tipoVenda: "encomenda", colecao: "colecao-2027", preco: 120,   custo: 89.90,  tamanhosDisp: ["P","M","G","GG","XG"], estoque: null, foto: null, desenho: "body" },
    { id: "c27-blusa-algodao",   nome: "Blusa no fio 30 100% algodão",         descricao: "Camiseta em malha fio 30, 100% algodão.",                                 categoria: "vestimentas", genero: "unissex",  tipoVenda: "encomenda", colecao: "colecao-2027", preco: 80,    custo: 59.90,  tamanhosDisp: ["P","M","G","GG","XG"], estoque: null, foto: null, desenho: "shirt" },
    { id: "c27-camisa-jogador",  nome: "Camisa jogador / goleiro",             descricao: "Camisa oficial de jogo para jogador ou goleiro.",                         categoria: "vestimentas", genero: "unissex",  tipoVenda: "encomenda", colecao: "colecao-2027", preco: 143,   custo: 109.90, tamanhosDisp: ["P","M","G","GG","XG"], estoque: null, foto: null, desenho: "shirt" },
    { id: "c27-calcao-jogador",  nome: "Calção jogador / goleiro",             descricao: "Calção oficial de jogo para jogador ou goleiro.",                         categoria: "vestimentas", genero: "unissex",  tipoVenda: "encomenda", colecao: "colecao-2027", preco: 90,    custo: 69.90,  tamanhosDisp: ["P","M","G","GG","XG"], estoque: null, foto: null, desenho: "shorts" },
    { id: "c27-kit-jogador",     nome: "Kit jogador (Camisa + Calção)",        descricao: "Conjunto com camisa e calção jogador / goleiro com valor promocional.",   categoria: "produtos",                      tipoVenda: "encomenda", colecao: "colecao-2027", preco: 209.7, custo: 179.80, tamanhosDisp: ["P","M","G","GG","XG"], estoque: null, foto: null, desenho: "kit" },
    { id: "c27-quarter-zip",     nome: "Quarter zip",                          descricao: "Suéter quarter zip oficial da Atlética.",                                 categoria: "vestimentas", genero: "unissex",  tipoVenda: "encomenda", colecao: "colecao-2027", preco: 160,   custo: 119.90, tamanhosDisp: ["P","M","G","GG","XG"], estoque: null, foto: null, desenho: "sweater" },
    { id: "c27-calca-moletom",   nome: "Calça de moletom",                     descricao: "Calça em moletom confortável oficial da Atlética.",                       categoria: "vestimentas", genero: "unissex",  tipoVenda: "encomenda", colecao: "colecao-2027", preco: 155,   custo: 115.90, tamanhosDisp: ["P","M","G","GG","XG"], estoque: null, foto: null, desenho: "pants" },
    { id: "c27-bermuda-moletom", nome: "Bermuda de moletom com bolso",         descricao: "Bermuda em moletom com bolsos laterais.",                                 categoria: "vestimentas", genero: "unissex",  tipoVenda: "encomenda", colecao: "colecao-2027", preco: 85,    custo: 64.90,  tamanhosDisp: ["P","M","G","GG","XG"], estoque: null, foto: null, desenho: "shorts" },
    { id: "c27-faixa-cabelo",    nome: "Faixa de cabelo dupla face",           descricao: "Faixa de cabeça dupla face oficial da Atlética.",                         categoria: "acessorios",                    tipoVenda: "encomenda", colecao: "colecao-2027", preco: 55,    custo: 39.90,  estoque: null, foto: null, desenho: "band" },

    // ESTOQUE REAL (Pronta entrega · itens disponíveis na Atlética)
    { id: "p-saia",          nome: "Saia de suplex com cauda no tule",     descricao: "Tecido suplex com detalhe em cauda no tule. Pronta entrega.",  categoria: "vestimentas", genero: "feminino",  tipoVenda: "estoque", preco: 105, custo: 79.90,  tamanhos: { P: 5, M: 0, G: 0, GG: 0, XG: 0 }, foto: null, desenho: "skirt" },
    { id: "p-camisa-branca", nome: "Camisa branca algodão",                descricao: "Blusa branca no fio 30, 100% algodão. Pronta entrega.",        categoria: "vestimentas", genero: "unissex",   tipoVenda: "estoque", preco: 80,  custo: 59.90,  tamanhos: { P: 0, M: 0, G: 2, GG: 0, XG: 0 }, foto: null, desenho: "shirt" },
    { id: "p-calca-sarja",   nome: "Calça cargo na sarja com dois bolsos", descricao: "Modelagem cargo em sarja com dois bolsos. Pronta entrega.",    categoria: "vestimentas", genero: "unissex",   tipoVenda: "estoque", preco: 230, custo: 189.90, tamanhos: { P: 2, M: 0, G: 0, GG: 0, XG: 0 }, foto: null, desenho: "pants" },
    { id: "p-body",          nome: "Body no suplex",                       descricao: "Body feminino no suplex. Pronta entrega.",                     categoria: "vestimentas", genero: "feminino",  tipoVenda: "estoque", preco: 120, custo: 89.90,  tamanhos: { P: 0, M: 4, G: 0, GG: 0, XG: 0 }, foto: null, desenho: "body" },
    { id: "p-bermuda",       nome: "Bermuda de moletom com bolso",         descricao: "Bermuda de moletom com bolsos. Pronta entrega.",               categoria: "vestimentas", genero: "masculino", tipoVenda: "estoque", preco: 85,  custo: 64.90,  tamanhos: { P: 0, M: 2, G: 0, GG: 0, XG: 0 }, foto: null, desenho: "shorts" },
    { id: "p-faixa",         nome: "Faixa de cabeça dupla face",           descricao: "Faixa de cabelo dupla face oficial. Pronta entrega.",          categoria: "acessorios",                     tipoVenda: "estoque", preco: 55,  custo: 39.90,  estoque: 3, foto: null, desenho: "band" },
    { id: "p-sacochila",     nome: "Sacochila",                            descricao: "Sacochila oficial da Atlética. Pronta entrega.",               categoria: "acessorios",                     tipoVenda: "estoque", preco: 10,  custo: 0,      estoque: 1, foto: null, desenho: "bag" },
    { id: "p-pochete",       nome: "Pochete",                              descricao: "Pochete oficial da Atlética. Pronta entrega.",                 categoria: "acessorios",                     tipoVenda: "estoque", preco: 25,  custo: 0,      estoque: 8, foto: null, desenho: "pouch" },
    { id: "p-bandana",       nome: "Bandana",                              descricao: "Bandana oficial da Atlética. Pronta entrega.",                 categoria: "acessorios",                     tipoVenda: "estoque", preco: 50,  custo: 0,      estoque: 5, foto: null, desenho: "bandana" },
  ],

  // ------------------------------------------------------------------
  // FOTOS DOS EVENTOS (links externos: Google Drive, Google Fotos, etc.)
  // Também pode ser gerenciado direto na Área da Diretoria > Produtos.
  // Exemplo:
  // { id: "calourada-2027", titulo: "Calourada 2027/1", data: "Março 2027",
  //   descricao: "Fotos oficiais da festa.", url: "https://drive.google.com/...", capa: "" }
  // ------------------------------------------------------------------
  fotosEventos: [],

  // ------------------------------------------------------------------
  // MODALIDADES ESPORTIVAS, BATERIA E CHEERLEADING (HORÁRIOS DE TREINO)
  // Pode ser gerenciado direto na Área da Diretoria > Treinos.
  // categoria: "esporte" | "bateria" | "cheer"
  // horarios: [{ dia: "Terça-feira", hora: "19h30 às 21h00" }]
  // ------------------------------------------------------------------
  treinos: [
    { id: "tr-futsal",   categoria: "esporte", nome: "Futsal",       naipe: "Masculino e Feminino", local: "", responsavel: "", obs: "", horarios: [] },
    { id: "tr-volei",    categoria: "esporte", nome: "Vôlei",        naipe: "Masculino e Feminino", local: "", responsavel: "", obs: "", horarios: [] },
    { id: "tr-handebol", categoria: "esporte", nome: "Handebol",     naipe: "Masculino e Feminino", local: "", responsavel: "", obs: "", horarios: [] },
    { id: "tr-basquete", categoria: "esporte", nome: "Basquete",     naipe: "Masculino e Feminino", local: "", responsavel: "", obs: "", horarios: [] },
    { id: "tr-natacao",  categoria: "esporte", nome: "Natação",      naipe: "Geral",                local: "", responsavel: "", obs: "", horarios: [] },
    { id: "tr-bateria",  categoria: "bateria", nome: "Bateria",      naipe: "Ensaios oficiais",     local: "", responsavel: "", obs: "Aberto para calouros e veteranos.", horarios: [] },
    { id: "tr-cheer",    categoria: "cheer",   nome: "Cheerleading", naipe: "Equipe oficial",       local: "", responsavel: "", obs: "Treinos de base, stunts e coreografias.", horarios: [] },
  ],

  // ------------------------------------------------------------------
  // CONTATOS DAS ÁREAS DA ATLÉTICA (cartões quadrados com foto e função)
  // Pode ser gerenciado direto na Área da Diretoria > Contatos.
  // telefone: somente números com DDD (ex.: "31999999999")
  // ------------------------------------------------------------------
  contatos: [
    { id: "ct-presidencia", area: "Presidência",         funcao: "Presidente",            nome: "", telefone: "", obs: "Assuntos gerais e institucional da Atlética.", foto: "" },
    { id: "ct-produtos",    area: "Produtos e Loja",     funcao: "Diretoria de Produtos", nome: "", telefone: "", obs: "Coleções, tamanhos, estoque e retiradas.", foto: "" },
    { id: "ct-financeiro",  area: "Financeiro",          funcao: "Diretoria Financeira",  nome: "", telefone: "", obs: "Pagamentos via Pix e planos Sócio Croco.", foto: "" },
    { id: "ct-eventos",     area: "Eventos e Ingressos", funcao: "Diretoria de Eventos",  nome: "", telefone: "", obs: "Festas, lotes e titularidade de ingressos.", foto: "" },
    { id: "ct-esportes",    area: "Esportes",            funcao: "Diretoria de Esportes", nome: "", telefone: "", obs: "Modalidades esportivas, treinos e jogos.", foto: "" },
    { id: "ct-bateria",     area: "Bateria",             funcao: "Diretoria de Bateria",  nome: "", telefone: "", obs: "Ensaios, instrumentos e entrada na bateria.", foto: "" },
    { id: "ct-cheer",       area: "Cheerleading",        funcao: "Diretoria de Cheer",    nome: "", telefone: "", obs: "Treinos, seletivas e equipe de cheer.", foto: "" },
    { id: "ct-marketing",   area: "Marketing",           funcao: "Diretoria de Marketing",nome: "", telefone: "", obs: "Parcerias, divulgação e fotos dos eventos.", foto: "" },
  ],

};
