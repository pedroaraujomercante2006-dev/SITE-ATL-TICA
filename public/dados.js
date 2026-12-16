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
     null = sem limite (usado nos planos de sócio).
   - Cada item fica entre { } e termina com uma vírgula. Vírgula
     sobrando no fim não tem problema; faltando, o site quebra.
   - "id" é o nome interno do item: sem espaço nem acento, e não pode
     repetir. Não mude o id de um item que já está à venda.
   - "foto": caminho de uma foto dentro da pasta fotos/, por exemplo
     "fotos/camisa-2027.jpg". Deixe null para mostrar uma etiqueta com o nome do item.
   - "desenho" (tipo do item, aparece quando não há foto): card, ticket, shirt, sweater,
     pants, shorts, mug, band, pin, kit.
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
      titulo: "Coleção Oficial 2027 · Pré-venda",
      subtitulo: "Sob encomenda · Quantidade ilimitada",
      descricao: "Peças oficiais da temporada 2027 produzidas sob demanda. Escolha seu tamanho sem risco de esgotar — a retirada é liberada nos plantões assim que o lote chegar da confecção.",
      capa: "assets/aistudio/DSC_2100_a12c4345.jpg",
      prazo: "Produção sob demanda · Retirada nos plantões após chegada do lote"
    },
  ],

  // ------------------------------------------------------------------
  // PRODUTOS DA LOJA
  // tipoVenda: "encomenda" (coleção, ilimitado) ou "estoque" (pronta entrega)
  // ------------------------------------------------------------------
  produtos: [
    // COLEÇÃO OFICIAL 2027 (Sob encomenda · quantidade ilimitada)
    { id: "c27-camisa", nome: "Camisa Oficial 2027",        descricao: "Dry fit azul-marinho da nova coleção com escudo do Croco.",          categoria: "vestimentas", genero: "unissex", tipoVenda: "encomenda", colecao: "colecao-2027", preco: 90,  precoSocio: 75,  custo: 42, tamanhosDisp: ["P","M","G","GG","XG"], estoque: null, foto: null, desenho: "shirt" },
    { id: "c27-sueter", nome: "Moletom / Suéter 2027",      descricao: "Quarter zip azul-marinho flanelado com bordado oficial da atlética.", categoria: "vestimentas", genero: "unissex", tipoVenda: "encomenda", colecao: "colecao-2027", preco: 160, precoSocio: 135, custo: 88, tamanhosDisp: ["P","M","G","GG","XG"], estoque: null, foto: null, desenho: "sweater" },
    { id: "c27-samba",  nome: "Shorts / Samba-canção 2027", descricao: "Tecido leve com estampa exclusiva do Crocodilo e elástico macio.",     categoria: "vestimentas", genero: "unissex", tipoVenda: "encomenda", colecao: "colecao-2027", preco: 65,  precoSocio: 52,  custo: 28, tamanhosDisp: ["P","M","G","GG","XG"], estoque: null, foto: null, desenho: "shorts" },

    // ESTOQUE (Pronta entrega · sobras de coleções anteriores e itens disponíveis na Atlética)
    { id: "p-camisa",  nome: "Camisa Coleção 2026 (Sobra)",     descricao: "Dry fit azul-marinho da temporada anterior. Pronta entrega.",  categoria: "vestimentas", genero: "unissex",   tipoVenda: "estoque", preco: 85,  precoSocio: 70,  custo: 42, tamanhos: { P: 2, M: 3, G: 5, GG: 0, XG: 1 }, foto: null, desenho: "shirt" },
    { id: "p-sueter",  nome: "Suéter quarter zip (Sobra)",      descricao: "Azul-marinho, bordado da atlética. Últimas peças em estoque.", categoria: "vestimentas", genero: "unissex",   tipoVenda: "estoque", preco: 155, precoSocio: 130, custo: 88, tamanhos: { P: 1, M: 3, G: 0, GG: 2, XG: 0 }, foto: null, desenho: "sweater" },
    { id: "p-calca",   nome: "Calça de moletom unissex",        descricao: "Moletom flanelado com bolsos.",                                categoria: "vestimentas", genero: "unissex",   tipoVenda: "estoque", preco: 155, precoSocio: 130, custo: 80, tamanhos: { P: 0, M: 0, G: 0, GG: 0, XG: 0 }, foto: null, desenho: "pants" },
    { id: "p-bermuda", nome: "Bermuda de moletom",              descricao: "Masculina, com bolso. Última unidade disponível.",             categoria: "vestimentas", genero: "masculino", tipoVenda: "estoque", preco: 85,  precoSocio: 70,  custo: 44, tamanhos: { P: 0, M: 1, G: 0, GG: 0, XG: 0 }, foto: null, desenho: "shorts" },
    { id: "p-faixa",   nome: "Faixa de cabelo",                 descricao: "\"Medicina Univaço\", azul-marinho ou branca.",                categoria: "acessorios",                     tipoVenda: "estoque", preco: 55,  precoSocio: 45,  custo: 22, estoque: 8,  foto: null, desenho: "band" },
    { id: "p-pin",     nome: "Pin Crocs Univaço",               descricao: "Escudo ou cabeça do crocodilo.",                               categoria: "acessorios",                     tipoVenda: "estoque", preco: 20,  precoSocio: 15,  custo: 6,  estoque: 30, foto: null, desenho: "pin" },
    { id: "p-caneca",  nome: "Caneca do Croco",                 descricao: "Porcelana 325 ml.",                                            categoria: "produtos",                       tipoVenda: "estoque", preco: 45,  precoSocio: 35,  custo: 18, estoque: 4,  foto: null, desenho: "mug" },
    { id: "p-kit",     nome: "Kit Calouro",                     descricao: "Camisa, caneca e pin com desconto.",                           categoria: "produtos",                       tipoVenda: "estoque", preco: 140, precoSocio: 115, custo: 66, estoque: 5,  foto: null, desenho: "kit" },
  ],

};
