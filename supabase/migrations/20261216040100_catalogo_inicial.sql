-- Catálogo inicial, copiado de public/dados.js (valores de EXEMPLO até a diretoria confirmar).
-- Depois disso, produtos, preços e estoque se editam pelo site, em Diretoria › Produtos e Estoque.
insert into public.itens (id, secao, nome, descricao, preco, custo, foto, desenho, categoria, genero, data, hora, local, beneficios, validade_meses, ordem) values
  ('socio-sem', 'socio', 'Sócio Croco semestral', 'Vale por 2027/1.', 60, 0, null, 'card', null, null, null, null, null, array['Desconto nos ingressos','Prioridade nos lotes','Desconto na Crocs Store'], null, 10),
  ('socio-anual', 'socio', 'Sócio Croco anual', 'Vale por 2027/1 e 2027/2.', 100, 0, null, 'card', null, null, null, null, null, array['Tudo do semestral','Kit de boas-vindas','Preço especial na Copa Med'], null, 20),
  ('ing-calourada', 'ingresso', 'Calourada 2027/1 · 1º lote', 'Festa de boas-vindas aos calouros.', 40, 12, null, 'ticket', null, null, '2027-03-13'::date, '22h', 'Local a confirmar', null, null, 30),
  ('ing-croco', 'ingresso', 'Croco Pass · Copa Crocodilo', 'Torcida dos jogos e o pós da Copa.', 20, 5, null, 'ticket', null, null, '2027-09-25'::date, '9h', 'Oasis Sand Sports', null, null, 40),
  ('ing-pre', 'ingresso', 'Calourada 2027/1 · pré-venda', 'Lote promocional encerrado.', 30, 12, null, 'ticket', null, null, '2027-03-13'::date, '22h', 'Local a confirmar', null, null, 50),
  ('p-camisa', 'produto', 'Camisa oficial 2027', 'Dry fit azul-marinho com o Croco.', 90, 42, null, 'shirt', 'vestimentas', 'unissex', null, null, null, null, null, 60),
  ('p-sueter', 'produto', 'Suéter quarter zip', 'Azul-marinho, bordado da atlética.', 160, 88, null, 'sweater', 'vestimentas', 'unissex', null, null, null, null, null, 70),
  ('p-calca', 'produto', 'Calça de moletom unissex', 'Moletom flanelado com bolsos.', 155, 80, null, 'pants', 'vestimentas', 'unissex', null, null, null, null, null, 80),
  ('p-bermuda', 'produto', 'Bermuda de moletom', 'Masculina, com bolso.', 85, 44, null, 'shorts', 'vestimentas', 'masculino', null, null, null, null, null, 90),
  ('p-faixa', 'produto', 'Faixa de cabelo', '"Medicina Univaço", azul-marinho ou branca.', 55, 22, null, 'band', 'acessorios', null, null, null, null, null, null, 100),
  ('p-pin', 'produto', 'Pin Crocs Univaço', 'Escudo ou cabeça do crocodilo.', 20, 6, null, 'pin', 'acessorios', null, null, null, null, null, null, 110),
  ('p-caneca', 'produto', 'Caneca do Croco', 'Porcelana 325 ml.', 45, 18, null, 'mug', 'produtos', null, null, null, null, null, null, 120),
  ('p-kit', 'produto', 'Kit Calouro', 'Camisa, caneca e pin com desconto.', 140, 66, null, 'kit', 'produtos', null, null, null, null, null, null, 130)
on conflict (id) do nothing;

insert into public.estoque (item_id, tamanho, quantidade, ordem) values
  ('ing-calourada', '', 4, 0),
  ('ing-croco', '', 120, 0),
  ('ing-pre', '', 0, 0),
  ('p-camisa', 'P', 5, 0),
  ('p-camisa', 'M', 8, 1),
  ('p-camisa', 'G', 8, 2),
  ('p-camisa', 'GG', 4, 3),
  ('p-sueter', 'P', 2, 0),
  ('p-sueter', 'M', 4, 1),
  ('p-sueter', 'G', 4, 2),
  ('p-sueter', 'GG', 2, 3),
  ('p-calca', 'P', 0, 0),
  ('p-calca', 'M', 0, 1),
  ('p-calca', 'G', 0, 2),
  ('p-calca', 'GG', 0, 3),
  ('p-bermuda', 'P', 0, 0),
  ('p-bermuda', 'M', 1, 1),
  ('p-bermuda', 'G', 0, 2),
  ('p-bermuda', 'GG', 0, 3),
  ('p-faixa', '', 8, 0),
  ('p-pin', '', 30, 0),
  ('p-caneca', '', 5, 0),
  ('p-kit', '', 10, 0)
on conflict (item_id, tamanho) do nothing;

update public.configuracoes set valor = '15' where chave = 'reserva_minutos';
