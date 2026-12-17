-- =====================================================================
-- Estoque real (Pronta Entrega) + Tabela oficial de valores (Sob Encomenda)
-- ---------------------------------------------------------------------
-- 1. Desativa todos os produtos de teste antigos (mantendo integridade
--    de eventuais pedidos antigos já registrados).
-- 2. Cadastra/atualiza os 13 itens da Coleção Oficial (Sob Encomenda ·
--    quantidade ilimitada) com os valores finais informados.
-- 3. Cadastra/atualiza os 9 itens reais do Estoque (Pronta Entrega) com
--    as quantidades exatas por tamanho/unidade.
--
-- Roda DEPOIS de 20261216230000_colecoes_e_encomenda.sql.
-- =====================================================================

-- Garante as colunas caso ainda não tenham sido criadas
alter table public.itens
  add column if not exists tipo_venda    text not null default 'estoque'
    check (tipo_venda in ('estoque', 'encomenda')),
  add column if not exists colecao       text
    check (colecao is null or char_length(btrim(colecao)) <= 80),
  add column if not exists tamanhos_disp text[];

-- 1. Desativa produtos de teste antigos (não apaga para preservar histórico)
update public.itens
   set ativo = false
 where secao = 'produto'
   and id in (
     'p-camisa', 'p-sueter', 'p-calca', 'p-pin', 'p-caneca', 'p-kit',
     'c27-camisa', 'c27-sueter', 'c27-samba'
   );

-- 2. Coleção Oficial (Sob Encomenda · Quantidade ilimitada)
insert into public.itens (
  id, secao, nome, descricao, preco, preco_socio, custo, desenho,
  categoria, genero, tipo_venda, colecao, tamanhos_disp, ativo, ordem
) values
  ('c27-top-faixa',       'produto', 'Top faixa de amarração no moline',     'Medida 3,70 × 20 cm, tecido moline com amarração versátil.',            95.00,  null, 72.90,  'top',     'vestimentas', 'feminino', 'encomenda', 'colecao-2027', null,                         true, 20),
  ('c27-saia',            'produto', 'Saia de suplex com cauda no tule',     'Tecido suplex com detalhe em cauda no tule.',                           105.00, null, 79.90,  'skirt',   'vestimentas', 'feminino', 'encomenda', 'colecao-2027', array['P','M','G','GG','XG'], true, 21),
  ('c27-calca-sarja',     'produto', 'Calça cargo na sarja com dois bolsos', 'Modelagem cargo em sarja resistente com dois bolsos.',                  230.00, null, 189.90, 'pants',   'vestimentas', 'unissex',  'encomenda', 'colecao-2027', array['P','M','G','GG','XG'], true, 22),
  ('c27-top-tube',        'produto', 'Top tube no suplex',                   'Modelo tomara que caia em suplex com ótimo caimento.',                  80.00,  null, 59.90,  'top',     'vestimentas', 'feminino', 'encomenda', 'colecao-2027', array['P','M','G','GG','XG'], true, 23),
  ('c27-body',            'produto', 'Body no suplex',                       'Body feminino em suplex confortável.',                                  120.00, null, 89.90,  'body',    'vestimentas', 'feminino', 'encomenda', 'colecao-2027', array['P','M','G','GG','XG'], true, 24),
  ('c27-blusa-algodao',   'produto', 'Blusa no fio 30 100% algodão',         'Camiseta em malha fio 30, 100% algodão.',                               80.00,  null, 59.90,  'shirt',   'vestimentas', 'unissex',  'encomenda', 'colecao-2027', array['P','M','G','GG','XG'], true, 25),
  ('c27-camisa-jogador',  'produto', 'Camisa jogador / goleiro',             'Camisa oficial de jogo para jogador ou goleiro.',                       143.00, null, 109.90, 'shirt',   'vestimentas', 'unissex',  'encomenda', 'colecao-2027', array['P','M','G','GG','XG'], true, 26),
  ('c27-calcao-jogador',  'produto', 'Calção jogador / goleiro',             'Calção oficial de jogo para jogador ou goleiro.',                       90.00,  null, 69.90,  'shorts',  'vestimentas', 'unissex',  'encomenda', 'colecao-2027', array['P','M','G','GG','XG'], true, 27),
  ('c27-kit-jogador',     'produto', 'Kit jogador (Camisa + Calção)',        'Conjunto com camisa e calção jogador / goleiro com valor promocional.', 209.70, null, 179.80, 'kit',     'produtos',    null,       'encomenda', 'colecao-2027', array['P','M','G','GG','XG'], true, 28),
  ('c27-quarter-zip',     'produto', 'Quarter zip',                          'Suéter quarter zip oficial da Atlética.',                               160.00, null, 119.90, 'sweater', 'vestimentas', 'unissex',  'encomenda', 'colecao-2027', array['P','M','G','GG','XG'], true, 29),
  ('c27-calca-moletom',   'produto', 'Calça de moletom',                     'Calça em moletom confortável oficial da Atlética.',                     155.00, null, 115.90, 'pants',   'vestimentas', 'unissex',  'encomenda', 'colecao-2027', array['P','M','G','GG','XG'], true, 30),
  ('c27-bermuda-moletom', 'produto', 'Bermuda de moletom com bolso',         'Bermuda em moletom com bolsos laterais.',                               85.00,  null, 64.90,  'shorts',  'vestimentas', 'unissex',  'encomenda', 'colecao-2027', array['P','M','G','GG','XG'], true, 31),
  ('c27-faixa-cabelo',    'produto', 'Faixa de cabelo dupla face',           'Faixa de cabeça dupla face oficial da Atlética.',                       55.00,  null, 39.90,  'band',    'acessorios',  null,       'encomenda', 'colecao-2027', null,                         true, 32)
on conflict (id) do update
   set nome          = excluded.nome,
       descricao     = excluded.descricao,
       preco         = excluded.preco,
       preco_socio   = excluded.preco_socio,
       custo         = excluded.custo,
       desenho       = excluded.desenho,
       categoria     = excluded.categoria,
       genero        = excluded.genero,
       tipo_venda    = excluded.tipo_venda,
       colecao       = excluded.colecao,
       tamanhos_disp = excluded.tamanhos_disp,
       ativo         = true,
       ordem         = excluded.ordem;

-- Garante que itens sob encomenda não tenham linhas de estoque físico
delete from public.estoque
 where item_id in (
   select id from public.itens where tipo_venda = 'encomenda'
 );

-- 3. Estoque real (Pronta Entrega)
insert into public.itens (
  id, secao, nome, descricao, preco, preco_socio, custo, desenho,
  categoria, genero, tipo_venda, colecao, tamanhos_disp, ativo, ordem
) values
  ('p-saia',          'produto', 'Saia de suplex com cauda no tule',     'Tecido suplex com detalhe em cauda no tule. Pronta entrega.', 105.00, null, 79.90,  'skirt',   'vestimentas', 'feminino',  'estoque', null, null, true, 60),
  ('p-camisa-branca', 'produto', 'Camisa branca algodão',                'Blusa branca no fio 30, 100% algodão. Pronta entrega.',       80.00,  null, 59.90,  'shirt',   'vestimentas', 'unissex',   'estoque', null, null, true, 61),
  ('p-calca-sarja',   'produto', 'Calça cargo na sarja com dois bolsos', 'Modelagem cargo em sarja com dois bolsos. Pronta entrega.',   230.00, null, 189.90, 'pants',   'vestimentas', 'unissex',   'estoque', null, null, true, 62),
  ('p-body',          'produto', 'Body no suplex',                       'Body feminino no suplex. Pronta entrega.',                    120.00, null, 89.90,  'body',    'vestimentas', 'feminino',  'estoque', null, null, true, 63),
  ('p-bermuda',       'produto', 'Bermuda de moletom com bolso',         'Bermuda de moletom com bolsos. Pronta entrega.',              85.00,  null, 64.90,  'shorts',  'vestimentas', 'masculino', 'estoque', null, null, true, 64),
  ('p-faixa',         'produto', 'Faixa de cabeça dupla face',           'Faixa de cabelo dupla face oficial. Pronta entrega.',         55.00,  null, 39.90,  'band',    'acessorios',  null,        'estoque', null, null, true, 65),
  ('p-sacochila',     'produto', 'Sacochila',                            'Sacochila oficial da Atlética. Pronta entrega.',              10.00,  null, 0.00,   'bag',     'acessorios',  null,        'estoque', null, null, true, 66),
  ('p-pochete',       'produto', 'Pochete',                              'Pochete oficial da Atlética. Pronta entrega.',                25.00,  null, 0.00,   'pouch',   'acessorios',  null,        'estoque', null, null, true, 67),
  ('p-bandana',       'produto', 'Bandana',                              'Bandana oficial da Atlética. Pronta entrega.',                50.00,  null, 0.00,   'bandana', 'acessorios',  null,        'estoque', null, null, true, 68)
on conflict (id) do update
   set nome          = excluded.nome,
       descricao     = excluded.descricao,
       preco         = excluded.preco,
       preco_socio   = excluded.preco_socio,
       custo         = excluded.custo,
       desenho       = excluded.desenho,
       categoria     = excluded.categoria,
       genero        = excluded.genero,
       tipo_venda    = 'estoque',
       colecao       = null,
       tamanhos_disp = null,
       ativo         = true,
       ordem         = excluded.ordem;

-- Limpa reservas/estoques antigos desses 9 itens e aplica as quantidades reais
delete from public.estoque
 where item_id in (
   'p-saia', 'p-camisa-branca', 'p-calca-sarja', 'p-body',
   'p-bermuda', 'p-faixa', 'p-sacochila', 'p-pochete', 'p-bandana'
 );

insert into public.estoque (item_id, tamanho, quantidade, ordem) values
  -- 5 saias - P
  ('p-saia', 'P',  5, 0),
  ('p-saia', 'M',  0, 1),
  ('p-saia', 'G',  0, 2),
  ('p-saia', 'GG', 0, 3),
  ('p-saia', 'XG', 0, 4),
  -- 2 camisas brancas - G
  ('p-camisa-branca', 'P',  0, 0),
  ('p-camisa-branca', 'M',  0, 1),
  ('p-camisa-branca', 'G',  2, 2),
  ('p-camisa-branca', 'GG', 0, 3),
  ('p-camisa-branca', 'XG', 0, 4),
  -- 2 calças sarja - P
  ('p-calca-sarja', 'P',  2, 0),
  ('p-calca-sarja', 'M',  0, 1),
  ('p-calca-sarja', 'G',  0, 2),
  ('p-calca-sarja', 'GG', 0, 3),
  ('p-calca-sarja', 'XG', 0, 4),
  -- 4 body - M
  ('p-body', 'P',  0, 0),
  ('p-body', 'M',  4, 1),
  ('p-body', 'G',  0, 2),
  ('p-body', 'GG', 0, 3),
  ('p-body', 'XG', 0, 4),
  -- 2 bermudas moletom - M
  ('p-bermuda', 'P',  0, 0),
  ('p-bermuda', 'M',  2, 1),
  ('p-bermuda', 'G',  0, 2),
  ('p-bermuda', 'GG', 0, 3),
  ('p-bermuda', 'XG', 0, 4),
  -- Acessórios (tamanho único)
  ('p-faixa',     '', 3, 0),
  ('p-sacochila', '', 1, 0),
  ('p-pochete',   '', 8, 0),
  ('p-bandana',   '', 5, 0);
