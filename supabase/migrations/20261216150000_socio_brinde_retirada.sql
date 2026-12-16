-- =====================================================================
-- Preço de sócio, total do lote, brinde por valor de compra e passe de
-- retirada dos produtos (RET-...) validado no plantão/portaria.
-- Roda DEPOIS do esquema inicial e do catálogo inicial.
-- =====================================================================

alter table public.itens add column if not exists preco_socio numeric(10,2) check (preco_socio is null or preco_socio >= 0);
alter table public.itens add column if not exists lote_total int check (lote_total is null or lote_total >= 0);
alter table public.pedidos add column if not exists brinde text;

create or replace view public.catalogo with (security_invoker = false) as
  select id, secao, nome, descricao, preco, foto, desenho, categoria, genero,
         data, hora, local, beneficios, ordem, preco_socio, lote_total
  from public.itens where ativo;
grant select on public.catalogo to anon, authenticated;

insert into public.configuracoes (chave, valor) values
  ('brinde_meta', '100'),
  ('brinde_nome', '"Adesivo + Tirante exclusivo A.A.A.M.U."')
on conflict (chave) do nothing;

-- passe de retirada: 1 por pedido pago com produto físico ou brinde
create table if not exists public.retiradas (
  codigo        text primary key check (codigo ~ '^RET-[A-Z0-9]{14}$'),
  pedido_id     text not null unique references public.pedidos (id) on delete cascade,
  cliente_id    uuid references auth.users (id) on delete set null,
  nome          text not null,
  itens         jsonb not null,            -- [{"id":"p-camisa:M","qtd":1,"nome":"...","brinde":false}]
  status        text not null default 'pronto' check (status in ('pronto','retirado')),
  retirado_em   timestamptz,
  entregue_por  text,
  criado_em     timestamptz not null default now()
);
create index if not exists retiradas_cliente_idx on public.retiradas (cliente_id);
alter table public.retiradas enable row level security;
drop policy if exists retiradas_ver on public.retiradas;
create policy retiradas_ver on public.retiradas for select to authenticated
  using (cliente_id = (select auth.uid()) or (select public.tem_permissao('pedidos')) or (select public.tem_permissao('portaria')));
revoke all on public.retiradas from anon, authenticated;
grant select on public.retiradas to authenticated;

-- sócio ativo = carteirinha válida hoje
create or replace function public._socio_ativo(p_uid uuid)
returns boolean language sql stable security definer set search_path = ''
as $$
  select p_uid is not null and exists (
    select 1 from public.socios s
    where s.cliente_id = p_uid and s.validade >= (now() at time zone 'America/Sao_Paulo')::date)
$$;

-- ---------------------------------------------------------------------
-- Compra: igual à anterior + preço de sócio + brinde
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
  v_socio boolean;
  v_preco numeric(10,2);
  v_meta  numeric;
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

  -- desconto de sócio: carteirinha ativa ou plano de sócio no mesmo carrinho
  v_socio := public._socio_ativo(v_uid) or exists (
    select 1 from jsonb_array_elements(p_itens) x join public.itens i on i.id = x ->> 'id'
    where i.secao = 'socio' and i.ativo);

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
    select c.iid, c.tam, sum(c.qtd)::int as qtd, i.nome, i.preco, i.preco_socio, i.secao,
           exists (select 1 from public.estoque e where e.item_id = c.iid) as tem_estoque
    from (select x ->> 'id' as iid, coalesce(x ->> 'tamanho', '') as tam, (x ->> 'qtd')::int as qtd
          from jsonb_array_elements(p_itens) x) c
    left join public.itens i on i.id = c.iid and i.ativo
    group by c.iid, c.tam, i.nome, i.preco, i.preco_socio, i.secao
  loop
    if r.nome is null then raise exception 'Um item do carrinho não está mais à venda.' using errcode = 'P0001'; end if;
    if r.qtd is null or r.qtd < 1 or r.qtd > 20 then raise exception 'Quantidade inválida.' using errcode = 'P0001'; end if;
    if r.secao = 'socio' and r.qtd > 1 then raise exception 'Um plano sócio por pedido.' using errcode = 'P0001'; end if;
    if r.tem_estoque then
      select greatest(0, e.quantidade - public._reservado(e.item_id, e.tamanho, v_id))::int into v_disp
      from public.estoque e where e.item_id = r.iid and e.tamanho = r.tam;
      if v_disp is null then raise exception '% sem esse tamanho.', r.nome using errcode = 'P0001'; end if;
      if r.qtd > v_disp then
        raise exception '%: só restam %. Ajuste o carrinho.', r.nome || case when r.tam <> '' then ' · Tam. ' || r.tam else '' end, v_disp
          using errcode = 'P0001';
      end if;
    end if;
    v_preco := case when v_socio and r.secao <> 'socio' and r.preco_socio > 0 and r.preco_socio < r.preco
                    then r.preco_socio else r.preco end;
    insert into public.pedido_itens (pedido_id, item_id, tamanho, qtd, preco_unit, nome)
    values (v_id, r.iid, r.tam, r.qtd, v_preco, r.nome || case when r.tam <> '' then ' · Tam. ' || r.tam else '' end);
    v_total := v_total + r.qtd * v_preco;
  end loop;

  select (valor #>> '{}')::numeric into v_meta from public.configuracoes where chave = 'brinde_meta';
  update public.pedidos set total = v_total,
    brinde = case when v_meta is not null and v_total >= v_meta
                  then (select valor #>> '{}' from public.configuracoes where chave = 'brinde_nome') end
  where pedidos.id = v_id;
  return query select v_id, v_total, v_exp;
end $$;

-- ---------------------------------------------------------------------
-- Pagamento confirmado: igual ao anterior + passe de retirada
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
  v_fis jsonb := '[]'::jsonb;
begin
  select * into o from public.pedidos where id = p_pedido for update;
  if not found then raise exception 'Pedido não encontrado.' using errcode = 'P0002'; end if;
  if o.status = 'pago' then return o; end if;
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
    else
      v_fis := v_fis || jsonb_build_object('id', case when r.tamanho <> '' then r.item_id || ':' || r.tamanho else r.item_id end,
                                           'qtd', r.qtd, 'nome', r.nome, 'brinde', false);
    end if;
  end loop;

  if o.brinde is not null then
    v_fis := v_fis || jsonb_build_object('id', 'brinde', 'qtd', 1, 'nome', o.brinde, 'brinde', true);
  end if;
  if jsonb_array_length(v_fis) > 0 then
    insert into public.retiradas (codigo, pedido_id, cliente_id, nome, itens)
    values ('RET-' || public._codigo(14), o.id, o.cliente_id, o.nome, v_fis)
    on conflict (pedido_id) do nothing;
  end if;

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

-- ---------------------------------------------------------------------
-- Portaria/plantão: ingresso (uso único), carteirinha e passe de retirada
-- ---------------------------------------------------------------------
create or replace function public.validar_codigo(p_codigo text)
returns jsonb
language plpgsql security definer set search_path = ''
as $$
declare
  c text := upper(btrim(coalesce(p_codigo, '')));
  v_quem text := lower(auth.jwt() ->> 'email');
  t public.ingressos; s public.socios; p public.retiradas; n int; k int;
begin
  if c like 'RET-%' then
    if not (public.tem_permissao('portaria') or public.tem_permissao('pedidos')) then
      raise exception 'Só a equipe dá baixa nas retiradas.' using errcode = '42501';
    end if;
    update public.retiradas set status = 'retirado', retirado_em = now(), entregue_por = v_quem
    where codigo = c and status = 'pronto' returning * into p;
    if found then
      return jsonb_build_object('resultado', 'retirada', 'nome', p.nome, 'pedido', p.pedido_id, 'itens', p.itens);
    end if;
    select * into p from public.retiradas where codigo = c;
    if found then
      return jsonb_build_object('resultado', 'retirado', 'nome', p.nome, 'pedido', p.pedido_id, 'itens', p.itens, 'retirado_em', p.retirado_em);
    end if;
    return jsonb_build_object('resultado', 'falso');
  end if;

  if not public.tem_permissao('portaria') then raise exception 'Só a equipe da portaria valida ingressos.' using errcode = '42501'; end if;

  update public.ingressos set usado_em = now(), validado_por = v_quem
  where codigo = c and usado_em is null
  returning * into t;
  if found then
    select count(*), count(*) filter (where criado_em < t.criado_em or (criado_em = t.criado_em and codigo <= t.codigo))
      into n, k from public.ingressos where pedido_id = t.pedido_id;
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

-- LGPD: também tira o nome dos passes de retirada
create or replace function public.excluir_minha_conta()
returns void
language plpgsql security definer set search_path = ''
as $$
declare v_uid uuid := auth.uid();
begin
  if v_uid is null then raise exception 'Não autenticado.' using errcode = '28000'; end if;
  update public.pedidos set nome = '(conta excluída)', email = null, whatsapp = null where cliente_id = v_uid;
  update public.ingressos set nome = '(conta excluída)' where cliente_id = v_uid;
  update public.retiradas set nome = '(conta excluída)' where cliente_id = v_uid;
  delete from public.socios where cliente_id = v_uid;
  delete from auth.users where id = v_uid;
end $$;

revoke execute on function public._socio_ativo(uuid) from public, anon, authenticated;
grant execute on function public.criar_pedido(jsonb, boolean) to authenticated;
grant execute on function public.validar_codigo(text) to authenticated;
grant execute on function public.excluir_minha_conta() to authenticated;
revoke execute on function public.confirmar_pagamento(text, text, text) from public, anon, authenticated;
grant execute on function public.confirmar_pagamento(text, text, text) to service_role;

-- Catálogo de EXEMPLO atualizado (preço de sócio, total do lote e tamanho XG), igual ao dados.js
update public.itens i set preco_socio = v.ps, lote_total = v.lt
from (values
  ('ing-calourada', 25, 80),
  ('ing-croco', 10, 200),
  ('ing-pre', 20, 50),
  ('p-camisa', 75, null),
  ('p-sueter', 135, null),
  ('p-calca', 130, null),
  ('p-bermuda', 70, null),
  ('p-faixa', 45, null),
  ('p-pin', 15, null),
  ('p-caneca', 35, null),
  ('p-kit', 115, null)
) v(id, ps, lt) where i.id = v.id;

insert into public.estoque (item_id, tamanho, quantidade, ordem) values
  ('ing-calourada', '', 4, 0),
  ('ing-croco', '', 120, 0),
  ('ing-pre', '', 0, 0),
  ('p-camisa', 'P', 2, 0),
  ('p-camisa', 'M', 3, 1),
  ('p-camisa', 'G', 8, 2),
  ('p-camisa', 'GG', 0, 3),
  ('p-camisa', 'XG', 4, 4),
  ('p-sueter', 'P', 2, 0),
  ('p-sueter', 'M', 4, 1),
  ('p-sueter', 'G', 0, 2),
  ('p-sueter', 'GG', 2, 3),
  ('p-sueter', 'XG', 1, 4),
  ('p-calca', 'P', 0, 0),
  ('p-calca', 'M', 0, 1),
  ('p-calca', 'G', 0, 2),
  ('p-calca', 'GG', 0, 3),
  ('p-calca', 'XG', 0, 4),
  ('p-bermuda', 'P', 0, 0),
  ('p-bermuda', 'M', 1, 1),
  ('p-bermuda', 'G', 0, 2),
  ('p-bermuda', 'GG', 0, 3),
  ('p-bermuda', 'XG', 0, 4),
  ('p-faixa', '', 8, 0),
  ('p-pin', '', 30, 0),
  ('p-caneca', '', 5, 0),
  ('p-kit', '', 10, 0)
on conflict (item_id, tamanho) do update set quantidade = excluded.quantidade, ordem = excluded.ordem;
