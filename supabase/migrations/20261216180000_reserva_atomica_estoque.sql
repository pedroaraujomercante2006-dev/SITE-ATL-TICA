-- =====================================================================
-- Reserva atômica de 15 minutos no banco de dados (carrinho + checkout)
-- ---------------------------------------------------------------------
-- Garante que dois alunos não consigam reservar ou comprar a última
-- unidade / último ingresso no mesmo segundo.
--
-- Roda DEPOIS de 20261216150000_socio_brinde_retirada.sql.
-- =====================================================================

-- ---------------------------------------------------------------------
-- Tabela de reservas ativas de carrinho (com carimbo de expiração)
-- ---------------------------------------------------------------------
create table if not exists public.reservas_carrinho (
  sessao_id   text        not null check (sessao_id ~ '^[A-Za-z0-9_-]{16,64}$'),
  cliente_id  uuid        references auth.users (id) on delete cascade,
  item_id     text        not null references public.itens (id) on delete cascade,
  tamanho     text        not null default '',
  qtd         int         not null check (qtd between 1 and 20),
  expira_em   timestamptz not null,
  criado_em   timestamptz not null default now(),
  primary key (sessao_id, item_id, tamanho)
);

create index if not exists reservas_carrinho_item_idx
  on public.reservas_carrinho (item_id, tamanho, expira_em);
create index if not exists reservas_carrinho_expira_idx
  on public.reservas_carrinho (expira_em);
create index if not exists reservas_carrinho_cliente_idx
  on public.reservas_carrinho (cliente_id) where cliente_id is not null;

comment on table public.reservas_carrinho is
  'Reservas temporárias de carrinho (15 min) controladas exclusivamente via RPC atômica com lock FOR UPDATE no estoque.';

alter table public.reservas_carrinho enable row level security;
revoke all on public.reservas_carrinho from public, anon, authenticated;

-- ---------------------------------------------------------------------
-- Limpeza de reservas vencidas (pedidos aguardando + carrinhos expirados)
-- ---------------------------------------------------------------------
create or replace function public._expirar()
returns void
language plpgsql security definer set search_path = ''
as $$
begin
  update public.pedidos
     set status = 'expirado'
   where status = 'aguardando'
     and expira_em is not null
     and expira_em <= now();

  delete from public.reservas_carrinho
   where expira_em <= now();
end $$;

-- ---------------------------------------------------------------------
-- Quantidade reservada por OUTROS clientes (pedidos aguardando + carrinhos)
-- ---------------------------------------------------------------------
create or replace function public._reservado_total(
  p_item        text,
  p_tamanho     text,
  p_exceto_ped  text default null,
  p_exceto_ses  text default null,
  p_exceto_uid  uuid default null
)
returns int
language sql stable security definer set search_path = ''
as $$
  select (
    coalesce((
      select sum(pi.qtd)::int
      from public.pedido_itens pi
      join public.pedidos p on p.id = pi.pedido_id
      where p.status = 'aguardando'
        and p.expira_em > now()
        and pi.item_id = p_item
        and pi.tamanho = p_tamanho
        and p.id is distinct from p_exceto_ped
    ), 0)
    +
    coalesce((
      select sum(rc.qtd)::int
      from public.reservas_carrinho rc
      where rc.expira_em > now()
        and rc.item_id = p_item
        and rc.tamanho = p_tamanho
        and not (
          (p_exceto_ses is not null and rc.sessao_id = p_exceto_ses and (rc.cliente_id is null or rc.cliente_id = p_exceto_uid))
          or (p_exceto_uid is not null and rc.cliente_id = p_exceto_uid)
        )
    ), 0)
  )::int
$$;

-- mantém assinatura antiga _reservado compatível (agora incluindo carrinhos)
create or replace function public._reservado(
  p_item    text,
  p_tamanho text,
  p_exceto  text default null
)
returns int
language sql stable security definer set search_path = ''
as $$
  select public._reservado_total(p_item, p_tamanho, p_exceto, null, null)
$$;

-- ---------------------------------------------------------------------
-- Disponibilidade pública para a loja (desconta reservas de outros)
-- Aceita p_sessao opcional para não descontar a própria reserva do aluno
-- ---------------------------------------------------------------------
drop function if exists public.disponibilidade();
create or replace function public.disponibilidade(p_sessao text default null)
returns table (
  item_id         text,
  tamanho         text,
  quantidade      int,
  disponivel      int,
  ordem           int,
  minha_reserva   int,
  minha_expira_em timestamptz
)
language plpgsql security definer set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
  v_ses text := case when p_sessao ~ '^[A-Za-z0-9_-]{16,64}$' then p_sessao else null end;
begin
  perform public._expirar();

  return query
  select
    e.item_id,
    e.tamanho,
    e.quantidade,
    greatest(0, e.quantidade - public._reservado_total(e.item_id, e.tamanho, null, v_ses, v_uid))::int as disponivel,
    e.ordem,
    coalesce((
      select sum(rc.qtd)::int
      from public.reservas_carrinho rc
      where rc.expira_em > now()
        and rc.item_id = e.item_id
        and rc.tamanho = e.tamanho
        and (
          (v_ses is not null and rc.sessao_id = v_ses and (rc.cliente_id is null or rc.cliente_id = v_uid))
          or (v_uid is not null and rc.cliente_id = v_uid)
        )
    ), 0)::int as minha_reserva,
    (
      select min(rc.expira_em)
      from public.reservas_carrinho rc
      where rc.expira_em > now()
        and (
          (v_ses is not null and rc.sessao_id = v_ses and (rc.cliente_id is null or rc.cliente_id = v_uid))
          or (v_uid is not null and rc.cliente_id = v_uid)
        )
    ) as minha_expira_em
  from public.estoque e
  join public.itens i on i.id = e.item_id
  where i.ativo
  order by e.item_id, e.ordem;
end $$;

-- ---------------------------------------------------------------------
-- Reserva atômica de carrinho (15 minutos) com lock FOR UPDATE
--   p_sessao: identificador único do navegador (16..64 chars)
--   p_itens:  [{"id":"p-camisa","tamanho":"M","qtd":1}, ...]
-- ---------------------------------------------------------------------
create or replace function public.reservar_carrinho(
  p_sessao text,
  p_itens  jsonb
)
returns table (expira_em timestamptz, reservado boolean)
language plpgsql security definer set search_path = ''
as $$
declare
  v_uid     uuid := auth.uid();
  v_min     int;
  v_exp     timestamptz;
  v_prev    timestamptz;
  v_disp    int;
  v_has     boolean := false;
  r         record;
begin
  if p_sessao is null or p_sessao !~ '^[A-Za-z0-9_-]{16,64}$' then
    raise exception 'Sessão de reserva inválida.' using errcode = 'P0001';
  end if;
  if jsonb_typeof(p_itens) <> 'array' or jsonb_array_length(p_itens) > 30 then
    raise exception 'Lista de itens do carrinho inválida.' using errcode = 'P0001';
  end if;

  perform public._expirar();

  if exists (
    select 1 from public.reservas_carrinho rc
    where rc.sessao_id = p_sessao
      and rc.cliente_id is not null
      and rc.cliente_id is distinct from v_uid
      and rc.expira_em > now()
  ) then
    raise exception 'Sessão de reserva vinculada a outra conta.' using errcode = '42501';
  end if;

  -- carrinho vazio: libera qualquer reserva desta sessão/usuário
  if jsonb_array_length(p_itens) = 0 then
    delete from public.reservas_carrinho rc
     where (rc.sessao_id = p_sessao and (rc.cliente_id is null or rc.cliente_id = v_uid))
        or (v_uid is not null and rc.cliente_id = v_uid);
    return query select null::timestamptz, false;
    return;
  end if;

  -- preserva o carimbo original de expiração se já houver reserva ativa
  -- (impede que alguém estenda os 15 min infinitamente mexendo no carrinho)
  select min(rc.expira_em) into v_prev
  from public.reservas_carrinho rc
  where rc.expira_em > now()
    and (
      (rc.sessao_id = p_sessao and (rc.cliente_id is null or rc.cliente_id = v_uid))
      or (v_uid is not null and rc.cliente_id = v_uid)
    );

  select (valor #>> '{}')::int into v_min
  from public.configuracoes where chave = 'reserva_minutos';

  v_exp := coalesce(v_prev, now() + make_interval(mins => coalesce(v_min, 15)));

  -- trava TODAS as linhas de estoque envolvidas em ordem determinística (evita deadlock e corrida)
  perform 1
  from public.estoque e
  where (e.item_id, e.tamanho) in (
    select x ->> 'id', coalesce(x ->> 'tamanho', '')
    from jsonb_array_elements(p_itens) x
    union
    select rc.item_id, rc.tamanho
    from public.reservas_carrinho rc
    where (rc.sessao_id = p_sessao and (rc.cliente_id is null or rc.cliente_id = v_uid))
       or (v_uid is not null and rc.cliente_id = v_uid)
  )
  order by e.item_id, e.tamanho
  for update of e;

  -- remove reservas antigas desta sessão/usuário antes de gravar o estado atual
  delete from public.reservas_carrinho rc
   where (rc.sessao_id = p_sessao and (rc.cliente_id is null or rc.cliente_id = v_uid))
      or (v_uid is not null and rc.cliente_id = v_uid);

  for r in
    select c.iid, c.tam, sum(c.qtd)::int as qtd, i.nome, i.secao,
           exists (select 1 from public.estoque e where e.item_id = c.iid) as tem_estoque
    from (
      select x ->> 'id' as iid,
             coalesce(x ->> 'tamanho', '') as tam,
             case when (x ->> 'qtd') ~ '^[0-9]{1,2}$' then (x ->> 'qtd')::int else null end as qtd
      from jsonb_array_elements(p_itens) x
    ) c
    left join public.itens i on i.id = c.iid and i.ativo
    group by c.iid, c.tam, i.nome, i.secao
    order by c.iid, c.tam
  loop
    if r.nome is null then
      raise exception 'Um item do carrinho não está mais disponível.' using errcode = 'P0001';
    end if;
    if r.qtd is null or r.qtd < 1 or r.qtd > 20 then
      raise exception 'Quantidade inválida.' using errcode = 'P0001';
    end if;
    if r.secao = 'socio' and r.qtd > 1 then
      raise exception 'Um plano sócio por pedido.' using errcode = 'P0001';
    end if;
    if r.tem_estoque then
      select greatest(0, e.quantidade - public._reservado_total(e.item_id, e.tamanho, null, p_sessao, v_uid))::int
        into v_disp
      from public.estoque e
      where e.item_id = r.iid and e.tamanho = r.tam;

      if v_disp is null then
        raise exception '% sem esse tamanho.', r.nome using errcode = 'P0001';
      end if;
      if r.qtd > v_disp then
        if v_disp = 0 then
          raise exception '% acabou de ser reservado por outro aluno.',
            r.nome || case when r.tam <> '' then ' · Tam. ' || r.tam else '' end
            using errcode = 'P0001';
        else
          raise exception '%: só restam % disponíveis agora. Ajuste o carrinho.',
            r.nome || case when r.tam <> '' then ' · Tam. ' || r.tam else '' end, v_disp
            using errcode = 'P0001';
        end if;
      end if;

      insert into public.reservas_carrinho (sessao_id, cliente_id, item_id, tamanho, qtd, expira_em)
      values (p_sessao, v_uid, r.iid, r.tam, r.qtd, v_exp);
      v_has := true;
    end if;
  end loop;

  return query select case when v_has then v_exp else null::timestamptz end, v_has;
end $$;

-- ---------------------------------------------------------------------
-- Libera manualmente a reserva de carrinho (ao esvaziar ou expirar)
-- ---------------------------------------------------------------------
create or replace function public.liberar_reserva_carrinho(p_sessao text)
returns void
language plpgsql security definer set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
begin
  if p_sessao is null or p_sessao !~ '^[A-Za-z0-9_-]{16,64}$' then
    return;
  end if;
  delete from public.reservas_carrinho rc
   where (rc.sessao_id = p_sessao and (rc.cliente_id is null or rc.cliente_id = v_uid))
      or (v_uid is not null and rc.cliente_id = v_uid);
end $$;

-- ---------------------------------------------------------------------
-- criar_pedido: converte a reserva do carrinho em pedido na mesma
-- transação atômica (com lock FOR UPDATE e carimbo de expiração no banco)
-- ---------------------------------------------------------------------
drop function if exists public.criar_pedido(jsonb, boolean);
create or replace function public.criar_pedido(
  p_itens        jsonb,
  p_avisar_whats boolean default false,
  p_sessao       text    default null
)
returns table (id text, total numeric, expira_em timestamptz)
language plpgsql security definer set search_path = ''
as $$
declare
  v_uid   uuid := auth.uid();
  v_ses   text := case when p_sessao ~ '^[A-Za-z0-9_-]{16,64}$' then p_sessao else null end;
  v_perf  public.perfis;
  v_id    text;
  v_min   int;
  v_total numeric(10,2) := 0;
  v_exp   timestamptz;
  v_prev  timestamptz;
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

  -- se já havia reserva de carrinho válida para este aluno/sessão, mantém o prazo restante
  -- (com mínimo de 5 min para concluir o Pix se o aluno clicou nos segundos finais)
  select min(rc.expira_em) into v_prev
  from public.reservas_carrinho rc
  where rc.expira_em > now()
    and ((v_ses is not null and rc.sessao_id = v_ses and (rc.cliente_id is null or rc.cliente_id = v_uid))
         or rc.cliente_id = v_uid);

  v_exp := greatest(
    coalesce(v_prev, now() + make_interval(mins => coalesce(v_min, 15))),
    now() + interval '5 minutes'
  );
  if v_exp > now() + make_interval(mins => coalesce(v_min, 15)) then
    v_exp := now() + make_interval(mins => coalesce(v_min, 15));
  end if;

  -- desconto de sócio: carteirinha ativa ou plano de sócio no mesmo carrinho
  v_socio := public._socio_ativo(v_uid) or exists (
    select 1 from jsonb_array_elements(p_itens) x join public.itens i on i.id = x ->> 'id'
    where i.secao = 'socio' and i.ativo);

  -- trava TODAS as linhas de estoque envolvidas na mesma ordem (evita deadlock e venda dupla)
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
    from (select x ->> 'id' as iid, coalesce(x ->> 'tamanho', '') as tam,
                 case when (x ->> 'qtd') ~ '^[0-9]{1,2}$' then (x ->> 'qtd')::int else null end as qtd
          from jsonb_array_elements(p_itens) x) c
    left join public.itens i on i.id = c.iid and i.ativo
    group by c.iid, c.tam, i.nome, i.preco, i.preco_socio, i.secao
    order by c.iid, c.tam
  loop
    if r.nome is null then raise exception 'Um item do carrinho não está mais à venda.' using errcode = 'P0001'; end if;
    if r.qtd is null or r.qtd < 1 or r.qtd > 20 then raise exception 'Quantidade inválida.' using errcode = 'P0001'; end if;
    if r.secao = 'socio' and r.qtd > 1 then raise exception 'Um plano sócio por pedido.' using errcode = 'P0001'; end if;
    if r.tem_estoque then
      select greatest(0, e.quantidade - public._reservado_total(e.item_id, e.tamanho, v_id, v_ses, v_uid))::int into v_disp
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

  -- libera as reservas de carrinho deste cliente/sessão na mesma transação (agora o pedido segura o estoque)
  delete from public.reservas_carrinho rc
   where (v_ses is not null and rc.sessao_id = v_ses and (rc.cliente_id is null or rc.cliente_id = v_uid))
      or rc.cliente_id = v_uid;

  select (valor #>> '{}')::numeric into v_meta from public.configuracoes where chave = 'brinde_meta';
  update public.pedidos set total = v_total,
    brinde = case when v_meta is not null and v_total >= v_meta
                  then (select valor #>> '{}' from public.configuracoes where chave = 'brinde_nome') end
  where pedidos.id = v_id;
  return query select v_id, v_total, v_exp;
end $$;

-- ---------------------------------------------------------------------
-- confirmar_pagamento: trava estoque FOR UPDATE, verifica expiração e
-- faz baixa estritamente atômica (where quantidade >= r.qtd) sem oversell
-- ---------------------------------------------------------------------
create or replace function public.confirmar_pagamento(
  p_pedido text,
  p_forma  text default 'Pix',
  p_ref    text default null
)
returns public.pedidos
language plpgsql security definer set search_path = ''
as $$
declare
  o      public.pedidos;
  r      record;
  k      int;
  v_val  date;
  v_hoje date := (now() at time zone 'America/Sao_Paulo')::date;
  v_fis  jsonb := '[]'::jsonb;
begin
  select * into o from public.pedidos where id = p_pedido for update;
  if not found then raise exception 'Pedido não encontrado.' using errcode = 'P0002'; end if;
  if o.status = 'pago' then return o; end if;

  -- impede confirmar pagamento após expiração da reserva de 15 minutos
  if o.status = 'aguardando' and o.origem = 'site' and o.expira_em is not null and o.expira_em <= now() then
    update public.pedidos set status = 'expirado' where id = o.id;
    raise exception 'A reserva de 15 minutos deste pedido expirou.' using errcode = 'P0001';
  end if;
  if o.status <> 'aguardando' then raise exception 'Pedido %: %.', o.id, o.status using errcode = 'P0001'; end if;

  -- trava as linhas de estoque envolvidas antes da baixa (evita corrida com venda manual/outro pedido)
  perform 1 from public.estoque e
  join public.pedido_itens pi on pi.item_id = e.item_id and pi.tamanho = e.tamanho
  where pi.pedido_id = o.id
  order by e.item_id, e.tamanho
  for update of e;

  for r in select pi.*, i.secao, i.validade_meses, i.nome as item_nome,
                  exists (select 1 from public.estoque e where e.item_id = pi.item_id and e.tamanho = pi.tamanho) as tem_estoque
           from public.pedido_itens pi join public.itens i on i.id = pi.item_id
           where pi.pedido_id = o.id order by pi.item_id, pi.tamanho
  loop
    if r.tem_estoque then
      update public.estoque
         set quantidade = quantidade - r.qtd
       where item_id = r.item_id
         and tamanho = r.tamanho
         and quantidade >= r.qtd;
      if not found then
        raise exception 'Estoque esgotado para %.', r.nome using errcode = 'P0001';
      end if;
    end if;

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
-- Permissões explícitas das novas funções (princípio do menor privilégio)
-- ---------------------------------------------------------------------
revoke execute on function public._expirar() from public, anon, authenticated;
revoke execute on function public._reservado(text, text, text) from public, anon, authenticated;
revoke execute on function public._reservado_total(text, text, text, text, uuid) from public, anon, authenticated;
revoke execute on function public.confirmar_pagamento(text, text, text) from public, anon, authenticated;

grant execute on function public.disponibilidade(text) to anon, authenticated;
grant execute on function public.reservar_carrinho(text, jsonb) to anon, authenticated;
grant execute on function public.liberar_reserva_carrinho(text) to anon, authenticated;
grant execute on function public.criar_pedido(jsonb, boolean, text) to authenticated;
grant execute on function public.confirmar_pagamento(text, text, text) to service_role;
