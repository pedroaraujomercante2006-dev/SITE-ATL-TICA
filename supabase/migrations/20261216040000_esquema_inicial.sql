-- =====================================================================
-- Site da Atlética Medicina Univaço: esquema inicial do banco (Supabase)
-- ---------------------------------------------------------------------
-- Tabelas: perfis, equipe (papéis da diretoria), itens (sócio, ingresso,
-- produto), estoque por tamanho, pedidos, itens do pedido, ingressos,
-- sócios, financeiro e configurações.
--
-- Segurança: RLS ligado em todas as tabelas. Tudo que mexe em estoque,
-- pagamento ou portaria passa por funções no servidor (RPC), nunca por
-- escrita direta do navegador. Preço sempre vem do banco, não do site.
-- =====================================================================

-- ---------------------------------------------------------------------
-- Papéis e permissões
-- ---------------------------------------------------------------------
create table public.equipe (
  email      text primary key check (email = lower(btrim(email))),
  nome       text not null,
  papel      text not null check (papel in ('presidente','financeiro','loja','portaria')),
  criado_em  timestamptz not null default now()
);
comment on table public.equipe is 'Quem é da diretoria e com qual papel. A Presidência cadastra pelo e-mail; vale assim que a pessoa entra com esse e-mail.';

-- papel de quem está logado (null = cliente comum)
create or replace function public.meu_papel()
returns text
language sql stable security definer set search_path = ''
as $$
  select e.papel from public.equipe e
  where e.email = lower(coalesce(auth.jwt() ->> 'email', ''))
    and coalesce((auth.jwt() -> 'user_metadata' ->> 'email_verified')::boolean, true)
$$;

-- a mesma tabela de permissões do site (ROLES no index.html)
create or replace function public.tem_permissao(p text)
returns boolean
language sql stable security definer set search_path = ''
as $$
  select coalesce(p = any (case public.meu_papel()
    when 'presidente' then array['produtos','estoque','venda','financeiro','pedidos','portaria','usuarios']
    when 'financeiro' then array['estoque','venda','financeiro','pedidos']
    when 'loja'       then array['produtos','estoque','venda','pedidos']
    when 'portaria'   then array['portaria']
    else array[]::text[] end), false)
$$;

-- ---------------------------------------------------------------------
-- Perfis dos clientes (1 por conta do Supabase Auth)
-- ---------------------------------------------------------------------
create table public.perfis (
  id              uuid primary key references auth.users (id) on delete cascade,
  nome            text not null check (char_length(btrim(nome)) between 3 and 120),
  whatsapp        text check (whatsapp ~ '^[0-9]{10,11}$'),
  whatsapp_ok     boolean not null default false,
  lgpd_aceito_em  timestamptz not null default now(),
  criado_em       timestamptz not null default now()
);
comment on table public.perfis is 'Dados do cliente. Nome vai no ingresso. WhatsApp é opcional.';

-- ---------------------------------------------------------------------
-- Catálogo: planos de sócio, ingressos e produtos
-- ---------------------------------------------------------------------
create table public.itens (
  id          text primary key check (id ~ '^[a-z0-9-]+$'),
  secao       text not null check (secao in ('socio','ingresso','produto')),
  nome        text not null,
  descricao   text not null default '',
  preco       numeric(10,2) not null check (preco >= 0),
  custo       numeric(10,2) not null default 0 check (custo >= 0),
  foto        text,
  desenho     text,
  categoria   text check (categoria in ('vestimentas','acessorios','produtos')),
  genero      text check (genero in ('masculino','feminino','unissex')),
  data        date,
  hora        text,
  local       text,
  beneficios  text[],
  validade_meses int,          -- planos de sócio
  ativo       boolean not null default true,
  ordem       int not null default 0,
  criado_em   timestamptz not null default now()
);

-- estoque: uma linha por item (tamanho '') ou por tamanho. Sem linha = sem limite (sócio).
create table public.estoque (
  item_id     text not null references public.itens (id) on delete cascade,
  tamanho     text not null default '',
  quantidade  int  not null check (quantidade >= 0),
  ordem       int  not null default 0,
  primary key (item_id, tamanho)
);

-- o custo é só da diretoria: o público lê o catálogo por esta visão
create view public.catalogo with (security_invoker = false) as
  select id, secao, nome, descricao, preco, foto, desenho, categoria, genero,
         data, hora, local, beneficios, ordem
  from public.itens where ativo;

-- ---------------------------------------------------------------------
-- Pedidos
-- ---------------------------------------------------------------------
create table public.pedidos (
  id             text primary key,
  cliente_id     uuid references auth.users (id) on delete set null,
  nome           text not null,
  email          text,
  whatsapp       text,
  total          numeric(10,2) not null check (total >= 0),
  status         text not null default 'aguardando' check (status in ('aguardando','pago','expirado','cancelado')),
  origem         text not null default 'site' check (origem in ('site','manual')),
  forma          text not null default 'Pix',
  criado_em      timestamptz not null default now(),
  expira_em      timestamptz,
  pago_em        timestamptz,
  registrado_por text,
  pagamento_ref  text unique        -- id do pagamento no Mercado Pago/Asaas (webhook)
);
create index pedidos_cliente_idx on public.pedidos (cliente_id);
create index pedidos_aguardando_idx on public.pedidos (expira_em) where status = 'aguardando';

create table public.pedido_itens (
  pedido_id   text not null references public.pedidos (id) on delete cascade,
  item_id     text not null references public.itens (id),
  tamanho     text not null default '',
  qtd         int  not null check (qtd > 0),
  preco_unit  numeric(10,2) not null,
  nome        text not null,
  primary key (pedido_id, item_id, tamanho)
);

-- ---------------------------------------------------------------------
-- Ingressos (QR único, uso único) e carteirinhas de sócio
-- ---------------------------------------------------------------------
create table public.ingressos (
  codigo        text primary key check (codigo ~ '^ING-[A-Z0-9]{16}$'),
  pedido_id     text not null references public.pedidos (id) on delete cascade,
  cliente_id    uuid references auth.users (id) on delete set null,
  item_id       text not null references public.itens (id),
  nome          text not null,
  evento        text not null,
  usado_em      timestamptz,
  validado_por  text,
  criado_em     timestamptz not null default now()
);
create index ingressos_cliente_idx on public.ingressos (cliente_id);
create index ingressos_pedido_idx on public.ingressos (pedido_id);

create table public.socios (
  codigo      text primary key check (codigo ~ '^SOC-[A-Z0-9]{16}$'),
  cliente_id  uuid references auth.users (id) on delete cascade,
  pedido_id   text not null references public.pedidos (id) on delete cascade,
  nome        text not null,
  plano       text not null,
  validade    date not null,
  criado_em   timestamptz not null default now()
);
create index socios_cliente_idx on public.socios (cliente_id);

-- ---------------------------------------------------------------------
-- Financeiro e configurações
-- ---------------------------------------------------------------------
create table public.financeiro (
  id          bigint generated always as identity primary key,
  tipo        text not null check (tipo in ('entrada','saida')),
  categoria   text not null,
  forma       text not null,
  valor       numeric(10,2) not null check (valor > 0),
  data        date not null default (now() at time zone 'America/Sao_Paulo')::date,
  descricao   text not null,
  automatico  boolean not null default false,
  pedido_id   text references public.pedidos (id) on delete set null,
  criado_por  text default lower(auth.jwt() ->> 'email'),
  criado_em   timestamptz not null default now()
);

create table public.configuracoes (
  chave  text primary key,
  valor  jsonb not null
);
insert into public.configuracoes (chave, valor) values
  ('reserva_minutos', '15'),
  ('pix_simulado', 'true');   -- trocar para false quando o Pix real (webhook) estiver ligado

-- ---------------------------------------------------------------------
-- Funções auxiliares
-- ---------------------------------------------------------------------
create or replace function public._codigo(n int)
returns text language sql volatile set search_path = ''
as $$
  select string_agg(substr('ABCDEFGHJKLMNPQRSTUVWXYZ23456789', 1 + (get_byte(b, i) % 32), 1), '')
  from (select extensions.gen_random_bytes(n) as b) r, generate_series(0, n - 1) i
$$;

-- quanto está reservado por pedidos aguardando Pix ainda no prazo
create or replace function public._reservado(p_item text, p_tamanho text, p_exceto text default null)
returns int language sql stable security definer set search_path = ''
as $$
  select coalesce(sum(pi.qtd), 0)::int
  from public.pedido_itens pi join public.pedidos p on p.id = pi.pedido_id
  where p.status = 'aguardando' and p.expira_em > now()
    and pi.item_id = p_item and pi.tamanho = p_tamanho
    and p.id is distinct from p_exceto
$$;

-- disponível para a loja (estoque menos reservas). Público: não expõe pedidos.
create or replace function public.disponibilidade()
returns table (item_id text, tamanho text, quantidade int, disponivel int, ordem int)
language sql stable security definer set search_path = ''
as $$
  select e.item_id, e.tamanho, e.quantidade,
         greatest(0, e.quantidade - public._reservado(e.item_id, e.tamanho))::int, e.ordem
  from public.estoque e join public.itens i on i.id = e.item_id
  where i.ativo
  order by e.item_id, e.ordem
$$;

-- marca como expirados os pedidos vencidos (chamado pelas outras funções)
create or replace function public._expirar()
returns void language sql security definer set search_path = ''
as $$
  update public.pedidos set status = 'expirado'
  where status = 'aguardando' and expira_em <= now();
$$;

-- ---------------------------------------------------------------------
-- Compra: cria o pedido e reserva o estoque de forma atômica
--   p_itens: [{"id":"p-camisa","tamanho":"M","qtd":2}, ...]
-- ---------------------------------------------------------------------
create or replace function public.criar_pedido(p_itens jsonb, p_avisar_whats boolean default false)
returns table (id text, total numeric, expira_em timestamptz)
language plpgsql security definer set search_path = ''
as $$
declare
  v_uid   uuid := auth.uid();
  v_perf  public.perfis;
  v_id    text;
  v_min   int;
  v_total numeric(10,2) := 0;
  v_exp   timestamptz;
  r       record;
  v_disp  int;
begin
  if v_uid is null then raise exception 'Entre na sua conta para comprar.' using errcode = '28000'; end if;
  select * into v_perf from public.perfis where perfis.id = v_uid;
  if not found then raise exception 'Complete seu cadastro antes de comprar.' using errcode = 'P0001'; end if;
  if jsonb_typeof(p_itens) <> 'array' or jsonb_array_length(p_itens) = 0 or jsonb_array_length(p_itens) > 30 then
    raise exception 'Carrinho vazio ou grande demais.' using errcode = 'P0001';
  end if;

  perform public._expirar();
  select (valor #>> '{}')::int into v_min from public.configuracoes where chave = 'reserva_minutos';
  v_exp := now() + make_interval(mins => coalesce(v_min, 15));

  -- trava as linhas de estoque envolvidas, sempre na mesma ordem (evita deadlock)
  perform 1 from public.estoque e
  join (select x ->> 'id' as iid, coalesce(x ->> 'tamanho', '') as tam from jsonb_array_elements(p_itens) x) c
    on c.iid = e.item_id and c.tam = e.tamanho
  order by e.item_id, e.tamanho
  for update of e;

  v_id := 'P-' || public._codigo(6);
  insert into public.pedidos (id, cliente_id, nome, email, whatsapp, total, status, origem, forma, expira_em)
  values (v_id, v_uid, v_perf.nome, lower(auth.jwt() ->> 'email'),
          case when p_avisar_whats and v_perf.whatsapp_ok then v_perf.whatsapp end,
          0, 'aguardando', 'site', 'Pix', v_exp);

  for r in
    select c.iid, c.tam, sum(c.qtd)::int as qtd, i.nome, i.preco, i.secao,
           exists (select 1 from public.estoque e where e.item_id = c.iid) as tem_estoque
    from (select x ->> 'id' as iid, coalesce(x ->> 'tamanho', '') as tam, (x ->> 'qtd')::int as qtd
          from jsonb_array_elements(p_itens) x) c
    left join public.itens i on i.id = c.iid and i.ativo
    group by c.iid, c.tam, i.nome, i.preco, i.secao
  loop
    if r.nome is null then raise exception 'Um item do carrinho não está mais à venda.' using errcode = 'P0001'; end if;
    if r.qtd is null or r.qtd < 1 or r.qtd > 20 then raise exception 'Quantidade inválida.' using errcode = 'P0001'; end if;
    if r.secao = 'socio' and r.qtd > 1 then raise exception 'Um plano sócio por pedido.' using errcode = 'P0001'; end if;
    if r.tem_estoque then
      select greatest(0, e.quantidade - public._reservado(e.item_id, e.tamanho))::int into v_disp
      from public.estoque e where e.item_id = r.iid and e.tamanho = r.tam;
      if v_disp is null then raise exception '% sem esse tamanho.', r.nome using errcode = 'P0001'; end if;
      if r.qtd > v_disp then
        raise exception '%: só restam %. Ajuste o carrinho.', r.nome || case when r.tam <> '' then ' · Tam. ' || r.tam else '' end, v_disp
          using errcode = 'P0001';
      end if;
    end if;
    insert into public.pedido_itens (pedido_id, item_id, tamanho, qtd, preco_unit, nome)
    values (v_id, r.iid, r.tam, r.qtd, r.preco, r.nome || case when r.tam <> '' then ' · Tam. ' || r.tam else '' end);
    v_total := v_total + r.qtd * r.preco;
  end loop;

  update public.pedidos set total = v_total where pedidos.id = v_id;
  return query select v_id, v_total, v_exp;
end $$;

-- ---------------------------------------------------------------------
-- Pagamento confirmado: baixa estoque, gera ingressos/carteirinha e lança
-- no financeiro. Só o servidor chama (webhook com chave secreta) ou as
-- funções abaixo. Ninguém do navegador chama direto.
-- ---------------------------------------------------------------------
create or replace function public.confirmar_pagamento(p_pedido text, p_forma text default 'Pix', p_ref text default null)
returns public.pedidos
language plpgsql security definer set search_path = ''
as $$
declare
  o  public.pedidos;
  r  record;
  k  int;
  v_val date;
  v_hoje date := (now() at time zone 'America/Sao_Paulo')::date;
begin
  select * into o from public.pedidos where id = p_pedido for update;
  if not found then raise exception 'Pedido não encontrado.' using errcode = 'P0002'; end if;
  if o.status = 'pago' then return o; end if;                -- idempotente (webhook repetido)
  if o.status <> 'aguardando' then raise exception 'Pedido %: %.', o.id, o.status using errcode = 'P0001'; end if;

  for r in select pi.*, i.secao, i.validade_meses, i.nome as item_nome
           from public.pedido_itens pi join public.itens i on i.id = pi.item_id
           where pi.pedido_id = o.id order by pi.item_id, pi.tamanho
  loop
    update public.estoque set quantidade = greatest(0, quantidade - r.qtd)
    where item_id = r.item_id and tamanho = r.tamanho;
    if r.secao = 'ingresso' then
      for k in 1..r.qtd loop
        insert into public.ingressos (codigo, pedido_id, cliente_id, item_id, nome, evento)
        values ('ING-' || public._codigo(16), o.id, o.cliente_id, r.item_id, o.nome, r.nome);
      end loop;
    elsif r.secao = 'socio' then
      v_val := case
        when r.validade_meses is not null then (date_trunc('month', v_hoje) + make_interval(months => r.validade_meses) - interval '1 day')::date
        when r.item_nome ~* 'anual' then make_date(extract(year from v_hoje)::int + case when extract(month from v_hoje) >= 11 then 1 else 0 end, 12, 31)
        else make_date(extract(year from v_hoje)::int + case when extract(month from v_hoje) >= 11 then 1 else 0 end, 6, 30) end;
      insert into public.socios (codigo, cliente_id, pedido_id, nome, plano, validade)
      values ('SOC-' || public._codigo(16), o.cliente_id, o.id, o.nome, r.nome, v_val);
    end if;
  end loop;

  update public.pedidos set status = 'pago', pago_em = now(), forma = coalesce(p_forma, forma),
         pagamento_ref = coalesce(p_ref, pagamento_ref)
  where id = o.id returning * into o;

  insert into public.financeiro (tipo, categoria, forma, valor, descricao, automatico, pedido_id, criado_por)
  values ('entrada',
          case when exists (select 1 from public.pedido_itens pi join public.itens i on i.id = pi.item_id
                            where pi.pedido_id = o.id and i.secao = 'ingresso') then 'Eventos' else 'Vendas' end,
          o.forma, o.total,
          case when o.origem = 'site' then 'Pedido do site ' else 'Venda manual ' end || o.id, true, o.id,
          coalesce(o.registrado_por, 'sistema'));
  return o;
end $$;

-- Pix SIMULADO (só enquanto configuracoes.pix_simulado = true). Some quando o Pix real entrar.
create or replace function public.simular_pagamento(p_pedido text)
returns public.pedidos
language plpgsql security definer set search_path = ''
as $$
declare o public.pedidos;
begin
  if coalesce((select (valor #>> '{}')::boolean from public.configuracoes where chave = 'pix_simulado'), false) is not true then
    raise exception 'Pagamento simulado desligado.' using errcode = '42501';
  end if;
  perform public._expirar();
  select * into o from public.pedidos where id = p_pedido;
  if not found or (o.cliente_id is distinct from auth.uid() and not public.tem_permissao('venda')) then
    raise exception 'Pedido não encontrado.' using errcode = 'P0002';
  end if;
  return public.confirmar_pagamento(p_pedido, 'Pix', null);
end $$;

-- Venda presencial/WhatsApp registrada pela diretoria (já entra como paga)
create or replace function public.venda_manual(p_item text, p_tamanho text, p_qtd int, p_forma text, p_nome text, p_whatsapp text default null)
returns public.pedidos
language plpgsql security definer set search_path = ''
as $$
declare
  i public.itens; v_id text; v_disp int; v_tem boolean;
  v_email text := lower(auth.jwt() ->> 'email');
begin
  if not public.tem_permissao('venda') then raise exception 'Sem permissão.' using errcode = '42501'; end if;
  if p_qtd is null or p_qtd < 1 or p_qtd > 200 then raise exception 'Quantidade inválida.' using errcode = 'P0001'; end if;
  if coalesce(btrim(p_nome), '') = '' then raise exception 'Informe o nome do comprador.' using errcode = 'P0001'; end if;
  if p_forma not in ('Pix','Dinheiro','Cartão','Transferência') then raise exception 'Forma inválida.' using errcode = 'P0001'; end if;
  select * into i from public.itens where id = p_item and ativo;
  if not found then raise exception 'Item não encontrado.' using errcode = 'P0002'; end if;
  perform public._expirar();
  select true into v_tem from public.estoque where item_id = p_item and tamanho = coalesce(p_tamanho, '') for update;
  if v_tem then
    select greatest(0, quantidade - public._reservado(item_id, tamanho))::int into v_disp
    from public.estoque where item_id = p_item and tamanho = coalesce(p_tamanho, '');
    if p_qtd > v_disp then raise exception 'Só % disponíveis.', v_disp using errcode = 'P0001'; end if;
  elsif exists (select 1 from public.estoque where item_id = p_item) then
    raise exception 'Tamanho inválido.' using errcode = 'P0001';
  end if;
  v_id := 'M-' || public._codigo(6);
  insert into public.pedidos (id, nome, whatsapp, total, status, origem, forma, registrado_por)
  values (v_id, btrim(p_nome), nullif(regexp_replace(coalesce(p_whatsapp, ''), '\D', '', 'g'), ''), p_qtd * i.preco,
          'aguardando', 'manual', p_forma, v_email);
  insert into public.pedido_itens (pedido_id, item_id, tamanho, qtd, preco_unit, nome)
  values (v_id, p_item, coalesce(p_tamanho, ''), p_qtd, i.preco,
          i.nome || case when coalesce(p_tamanho, '') <> '' then ' · Tam. ' || p_tamanho else '' end);
  return public.confirmar_pagamento(v_id, p_forma, null);
end $$;

-- ---------------------------------------------------------------------
-- Portaria: valida o QR. Uso único garantido no servidor (update atômico).
-- ---------------------------------------------------------------------
create or replace function public.validar_codigo(p_codigo text)
returns jsonb
language plpgsql security definer set search_path = ''
as $$
declare
  c text := upper(btrim(coalesce(p_codigo, '')));
  t public.ingressos; s public.socios; n int; k int;
begin
  if not public.tem_permissao('portaria') then raise exception 'Só a equipe da portaria valida ingressos.' using errcode = '42501'; end if;

  update public.ingressos set usado_em = now(), validado_por = lower(auth.jwt() ->> 'email')
  where codigo = c and usado_em is null
  returning * into t;
  if found then
    select count(*), count(*) filter (where codigo <= t.codigo) into n, k from public.ingressos where pedido_id = t.pedido_id;
    return jsonb_build_object('resultado', 'liberado', 'nome', t.nome, 'evento', t.evento,
                              'pedido', t.pedido_id, 'n', k, 'de', n);
  end if;

  select * into t from public.ingressos where codigo = c;
  if found then
    return jsonb_build_object('resultado', 'usado', 'nome', t.nome, 'evento', t.evento, 'usado_em', t.usado_em);
  end if;

  select * into s from public.socios where codigo = c;
  if found then
    return jsonb_build_object('resultado', case when s.validade >= (now() at time zone 'America/Sao_Paulo')::date then 'socio' else 'socio_vencido' end,
                              'nome', s.nome, 'plano', s.plano, 'validade', s.validade);
  end if;
  return jsonb_build_object('resultado', 'falso');
end $$;

-- ---------------------------------------------------------------------
-- LGPD: o cliente apaga a própria conta. Vendas ficam sem nome (contabilidade).
-- ---------------------------------------------------------------------
create or replace function public.excluir_minha_conta()
returns void
language plpgsql security definer set search_path = ''
as $$
declare v_uid uuid := auth.uid();
begin
  if v_uid is null then raise exception 'Não autenticado.' using errcode = '28000'; end if;
  update public.pedidos set nome = '(conta excluída)', email = null, whatsapp = null where cliente_id = v_uid;
  update public.ingressos set nome = '(conta excluída)' where cliente_id = v_uid;
  delete from public.socios where cliente_id = v_uid;
  delete from auth.users where id = v_uid;   -- apaga perfil em cascata; pedidos ficam com cliente_id nulo
end $$;

-- ---------------------------------------------------------------------
-- Permissões das funções: o navegador só chama as públicas
-- ---------------------------------------------------------------------
revoke execute on all functions in schema public from public, anon, authenticated;
grant execute on function public.meu_papel()                 to authenticated;
grant execute on function public.tem_permissao(text)         to authenticated;
grant execute on function public.disponibilidade()           to anon, authenticated;
grant execute on function public.criar_pedido(jsonb, boolean) to authenticated;
grant execute on function public.simular_pagamento(text)     to authenticated;
grant execute on function public.venda_manual(text, text, int, text, text, text) to authenticated;
grant execute on function public.validar_codigo(text)        to authenticated;
grant execute on function public.excluir_minha_conta()       to authenticated;
-- confirmar_pagamento: só service_role (webhook do Pix real, numa Cloudflare Function)
grant execute on function public.confirmar_pagamento(text, text, text) to service_role;
alter default privileges in schema public revoke execute on functions from public, anon, authenticated;

-- ---------------------------------------------------------------------
-- RLS: liga em tudo e libera só o necessário
-- ---------------------------------------------------------------------
alter table public.equipe        enable row level security;
alter table public.perfis        enable row level security;
alter table public.itens         enable row level security;
alter table public.estoque       enable row level security;
alter table public.pedidos       enable row level security;
alter table public.pedido_itens  enable row level security;
alter table public.ingressos     enable row level security;
alter table public.socios        enable row level security;
alter table public.financeiro    enable row level security;
alter table public.configuracoes enable row level security;

-- equipe: cada um vê a própria linha; a Presidência vê e edita todas
create policy equipe_ver on public.equipe for select to authenticated
  using (email = lower(auth.jwt() ->> 'email') or (select public.tem_permissao('usuarios')));
create policy equipe_editar on public.equipe for all to authenticated
  using ((select public.tem_permissao('usuarios'))) with check ((select public.tem_permissao('usuarios')));

-- perfis: o cliente vê e edita o próprio; a diretoria (pedidos) vê todos
create policy perfis_ver on public.perfis for select to authenticated
  using (id = (select auth.uid()) or (select public.tem_permissao('pedidos')));
create policy perfis_criar on public.perfis for insert to authenticated
  with check (id = (select auth.uid()));
create policy perfis_editar on public.perfis for update to authenticated
  using (id = (select auth.uid())) with check (id = (select auth.uid()));

-- itens: catálogo público pela visão "catalogo"; tabela completa (com custo) só diretoria
create policy itens_ver on public.itens for select to authenticated
  using ((select public.tem_permissao('produtos')) or (select public.tem_permissao('estoque')) or (select public.tem_permissao('venda')));
create policy itens_editar on public.itens for all to authenticated
  using ((select public.tem_permissao('produtos'))) with check ((select public.tem_permissao('produtos')));

-- estoque: leitura pública (quantidades), escrita só diretoria
create policy estoque_ver on public.estoque for select to anon, authenticated using (true);
create policy estoque_editar on public.estoque for all to authenticated
  using ((select public.tem_permissao('estoque')) or (select public.tem_permissao('produtos')))
  with check ((select public.tem_permissao('estoque')) or (select public.tem_permissao('produtos')));

-- pedidos: o cliente vê os seus; diretoria (pedidos/financeiro) vê todos. Escrita só via funções.
create policy pedidos_ver on public.pedidos for select to authenticated
  using (cliente_id = (select auth.uid()) or (select public.tem_permissao('pedidos')) or (select public.tem_permissao('financeiro')));
create policy pedido_itens_ver on public.pedido_itens for select to authenticated
  using (exists (select 1 from public.pedidos p where p.id = pedido_id
                 and (p.cliente_id = (select auth.uid()) or (select public.tem_permissao('pedidos')) or (select public.tem_permissao('financeiro')))));

-- ingressos e sócios: o dono vê os seus; diretoria vê todos. Escrita só via funções.
create policy ingressos_ver on public.ingressos for select to authenticated
  using (cliente_id = (select auth.uid()) or (select public.tem_permissao('pedidos')) or (select public.tem_permissao('portaria')));
create policy socios_ver on public.socios for select to authenticated
  using (cliente_id = (select auth.uid()) or (select public.tem_permissao('pedidos')));

-- financeiro: só quem tem permissão de financeiro; lançamentos automáticos não se editam
create policy fin_ver on public.financeiro for select to authenticated
  using ((select public.tem_permissao('financeiro')));
create policy fin_criar on public.financeiro for insert to authenticated
  with check ((select public.tem_permissao('financeiro')) and not automatico and pedido_id is null);

-- configurações: leitura pública, edição pela Presidência
create policy config_ver on public.configuracoes for select to anon, authenticated using (true);
create policy config_editar on public.configuracoes for update to authenticated
  using ((select public.tem_permissao('usuarios'))) with check ((select public.tem_permissao('usuarios')));

-- privilégios de tabela (o RLS acima decide as linhas)
revoke all on all tables in schema public from anon, authenticated;
grant select on public.catalogo, public.estoque, public.configuracoes to anon, authenticated;
grant select, insert, update, delete on public.equipe, public.itens, public.estoque to authenticated;
grant select, insert, update on public.perfis to authenticated;
grant select on public.pedidos, public.pedido_itens, public.ingressos, public.socios to authenticated;
grant select, insert on public.financeiro to authenticated;
grant update on public.configuracoes to authenticated;
