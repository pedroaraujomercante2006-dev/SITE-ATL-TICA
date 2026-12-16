/* =====================================================================
   DADOS DO SITE DA ATLÉTICA
   ---------------------------------------------------------------------
   Este é o ÚNICO arquivo que você precisa mexer para mudar produtos,
   preços, estoques, ingressos e planos de sócio.

   Regras simples:
   - Mude só o que está entre aspas "..." ou os números.
   - Preço e custo são em reais, com PONTO no lugar da vírgula: 89.90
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
    { id: "ing-calourada", nome: "Calourada 2027/1 · 1º lote", descricao: "Data e local a confirmar pela diretoria.", preco: 40, custo: 12, estoque: 4,   foto: null, desenho: "ticket" },
    { id: "ing-croco",     nome: "Croco Pass · Copa Crocodilo", descricao: "Torcida dos jogos e o pós da Copa.",     preco: 20, custo: 5,  estoque: 120, foto: null, desenho: "ticket" },
    { id: "ing-pre",       nome: "Calourada 2027/1 · pré-venda", descricao: "Lote promocional encerrado.",           preco: 30, custo: 12, estoque: 0,   foto: null, desenho: "ticket" },
  ],

  // ------------------------------------------------------------------
  // PRODUTOS DA LOJA
  // ------------------------------------------------------------------
  produtos: [
    { id: "p-camisa",  nome: "Camisa oficial 2027",       descricao: "Dry fit azul-marinho com o Croco.",            preco: 90,  custo: 42, estoque: 25, foto: null, desenho: "shirt" },
    { id: "p-sueter",  nome: "Suéter quarter zip",        descricao: "Azul-marinho, bordado da atlética.",           preco: 160, custo: 88, estoque: 12, foto: null, desenho: "sweater" },
    { id: "p-calca",   nome: "Calça de moletom unissex",  descricao: "Moletom flanelado com bolsos.",                preco: 155, custo: 80, estoque: 0,  foto: null, desenho: "pants" },
    { id: "p-bermuda", nome: "Bermuda de moletom",        descricao: "Masculina, com bolso.",                        preco: 85,  custo: 44, estoque: 1,  foto: null, desenho: "shorts" },
    { id: "p-caneca",  nome: "Caneca do Croco",           descricao: "Porcelana 325 ml.",                            preco: 45,  custo: 18, estoque: 5,  foto: "/assets/aistudio/DSC_1553_46876a77.jpg", desenho: "mug" },
    { id: "p-faixa",   nome: "Faixa de cabelo",           descricao: "\"Medicina Univaço\", azul-marinho ou branca.", preco: 55,  custo: 22, estoque: 8,  foto: null, desenho: "band" },
    { id: "p-pin",     nome: "Pin Crocs Univaço",         descricao: "Escudo ou cabeça do crocodilo.",               preco: 20,  custo: 6,  estoque: 30, foto: null, desenho: "pin" },
    { id: "p-kit",     nome: "Kit Calouro",               descricao: "Camisa, caneca e pin com desconto.",           preco: 140, custo: 66, estoque: 10, foto: null, desenho: "kit" },
  ],

};
