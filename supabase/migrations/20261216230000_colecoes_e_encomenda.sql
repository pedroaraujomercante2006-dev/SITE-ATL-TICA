-- =====================================================================
-- Coleções (Sob Encomenda, estoque ilimitado) x Estoque (Pronta Entrega)
-- ---------------------------------------------------------------------
-- 1. Adiciona colunas tipo_venda ('estoque' | 'encomenda'), colecao e
--    tamanhos_disp em public.itens, e expõe na view public.catalogo.
-- 2. Atualiza reservar_carrinho, criar_pedido, confirmar_pagamento e
--    venda_manual para que itens com tipo_venda = 'encomenda' tenham
--    quantidade ilimitada (sem travar nem descontar do estoque físico),
--    mantendo controle atômico estrito para itens de 'estoque' e ingressos.
-- 3. Cadastra a coleção exemplo "Coleção Oficial 2027 · Pré-venda" com
--    3 produtos sob encomenda (c27-camisa, c27-sueter, c27-samba).
--
-- Roda DEPOIS de 20261216220000_plantao_e_desfazer_entrega.sql.
-- =====================================================================

alter table public.itens
  add column if not exists tipo_venda    text   not null default 'estoque'
    check (tipo_venda in ('estoque', 'encomenda')),
  add column if not exists colecao       text
    check (colecao is null or char_length(btrim(colecao)) <= 80),
  add column if not exists tamanhos_disp text[];

comment on column public.itens.tipo_venda is 'estoque = pronta entrega com controle físico; encomenda = coleção sob encomenda com quantidade ilimitada.';
comment on column public.itens.colecao is 'Identificador/nome da coleção para produtos sob encomenda (ex.: colecao-2027).';
comment on column public.itens.tamanhos_disp is 'Lista de tamanhos aceitos para itens sob encomenda (ex.: {P,M,G,GG,XG}).';

-- Expõe os novos campos públicos na view catalogo (sem custo)
create or replace view public.catalogo with (security_invoker = false) as
  select id, secao, nome, descricao, preco, foto, desenho, categoria, genero,
         data, hora, local, beneficios, ordem, preco_socio, lote_total,
         tipo_venda, colecao, tamanhos_disp
  from public.itens
  where ativo;

grant select on public.catalogo to anon, authenticated;

-- ---------------------------------------------------------------------
-- disponibilidade: ignora linhas de estoque de itens 'encomenda'
-- ---------------------------------------------------------------------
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
    and i.tipo_venda <> 'encomenda'
  order by e.item_id, e.ordem;
end $$;

-- ---------------------------------------------------------------------
-- reservar_carrinho: ignora estoque físico para tipo_venda = 'encomenda'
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

  if jsonb_array_length(p_itens) = 0 then
    delete from public.reservas_carrinho rc
     where (rc.sessao_id = p_sessao and (rc.cliente_id is null or rc.cliente_id = v_uid))
        or (v_uid is not null and rc.cliente_id = v_uid);
    return query select null::timestamptz, false;
    return;
  end if;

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

  delete from public.reservas_carrinho rc
   where (rc.sessao_id = p_sessao and (rc.cliente_id is null or rc.cliente_id = v_uid))
      or (v_uid is not null and rc.cliente_id = v_uid);

  for r in
    select c.iid, c.tam, sum(c.qtd)::int as qtd, i.nome, i.secao, i.tipo_venda, i.tamanhos_disp,
           (i.tipo_venda <> 'encomenda' and exists (select 1 from public.estoque e where e.item_id = c.iid)) as tem_estoque
    from (
      select x ->> 'id' as iid,
             coalesce(x ->> 'tamanho', '') as tam,
             case when (x ->> 'qtd') ~ '^[0-9]{1,2}$' then (x ->> 'qtd')::int else null end as qtd
      from jsonb_array_elements(p_itens) x
    ) c
    left join public.itens i on i.id = c.iid and i.ativo
    group by c.iid, c.tam, i.nome, i.secao, i.tipo_venda, i.tamanhos_disp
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
    if r.tipo_venda = 'encomenda' then
      if r.tamanhos_disp is not null and array_length(r.tamanhos_disp, 1) > 0 and not (r.tam = any(r.tamanhos_disp)) then
        raise exception '% sem esse tamanho.', r.nome using errcode = 'P0001';
      end if;
      continue;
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
-- criar_pedido: preserva turma + preço de sócio e libera estoque ilimitado
-- para itens com tipo_venda = 'encomenda' (decidido no servidor)
-- ---------------------------------------------------------------------
create or replace function public.criar_pedido(
  p_itens        jsonb,
  p_avisar_whats boolean default false,
  p_sessao       text    default null,
  p_turma        text    default null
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
  v_orig  numeric(10,2) := 0;
  v_desc  numeric(10,2) := 0;
  v_exp   timestamptz;
  v_prev  timestamptz;
  v_socio boolean;
  v_preco numeric(10,2);
  v_meta  numeric;
  v_turma text;
  r       record;
  v_disp  int;
begin
  if v_uid is null then raise exception 'Entre na sua conta para comprar.' using errcode = '28000'; end if;
  select * into v_perf from public.perfis where perfis.id = v_uid;
  if not found then raise exception 'Complete seu cadastro antes de comprar.' using errcode = 'P0001'; end if;
  if jsonb_typeof(p_itens) <> 'array' or jsonb_array_length(p_itens) = 0 or jsonb_array_length(p_itens) > 30 then
    raise exception 'Carrinho vazio ou grande demais.' using errcode = 'P0001';
  end if;

  v_turma := nullif(left(regexp_replace(btrim(coalesce(nullif(btrim(coalesce(p_turma, '')), ''), v_perf.turma, '')), '\s+', ' ', 'g'), 60), '');
  if p_turma is not null and btrim(p_turma) <> '' and not public._turma_valida(v_turma) then
    raise exception 'Selecione uma turma válida.' using errcode = 'P0001';
  end if;
  if v_turma is not null and public._turma_valida(v_turma) and v_turma is distinct from v_perf.turma then
    update public.perfis set turma = v_turma where perfis.id = v_uid;
  end if;

  perform public._expirar();

  select (valor #>> '{}')::int into v_min from public.configuracoes where chave = 'reserva_minutos';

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

  v_socio := public._socio_ativo(v_uid) or exists (
    select 1 from jsonb_array_elements(p_itens) x join public.itens i on i.id = x ->> 'id'
    where i.secao = 'socio' and i.ativo);

  perform 1 from public.estoque e
  join (select x ->> 'id' as iid, coalesce(x ->> 'tamanho', '') as tam from jsonb_array_elements(p_itens) x) c
    on c.iid = e.item_id and c.tam = e.tamanho
  order by e.item_id, e.tamanho
  for update of e;

  v_id := 'P-' || public._codigo(6);
  insert into public.pedidos (id, cliente_id, nome, email, whatsapp, turma, is_socio, total, valor_original, desconto_socio, status, origem, forma, expira_em)
  values (v_id, v_uid, v_perf.nome, lower(auth.jwt() ->> 'email'),
          case when p_avisar_whats and v_perf.whatsapp_ok then v_perf.whatsapp end,
          v_turma, v_socio, 0, 0, 0, 'aguardando', 'site', 'Pix', v_exp);

  for r in
    select c.iid, c.tam, sum(c.qtd)::int as qtd, i.nome, i.preco, i.preco_socio, i.secao, i.tipo_venda, i.tamanhos_disp,
           (i.tipo_venda <> 'encomenda' and exists (select 1 from public.estoque e where e.item_id = c.iid)) as tem_estoque
    from (select x ->> 'id' as iid, coalesce(x ->> 'tamanho', '') as tam,
                 case when (x ->> 'qtd') ~ '^[0-9]{1,2}$' then (x ->> 'qtd')::int else null end as qtd
          from jsonb_array_elements(p_itens) x) c
    left join public.itens i on i.id = c.iid and i.ativo
    group by c.iid, c.tam, i.nome, i.preco, i.preco_socio, i.secao, i.tipo_venda, i.tamanhos_disp
    order by c.iid, c.tam
  loop
    if r.nome is null then raise exception 'Um item do carrinho não está mais à venda.' using errcode = 'P0001'; end if;
    if r.qtd is null or r.qtd < 1 or r.qtd > 20 then raise exception 'Quantidade inválida.' using errcode = 'P0001'; end if;
    if r.secao = 'socio' and r.qtd > 1 then raise exception 'Um plano sócio por pedido.' using errcode = 'P0001'; end if;
    if r.tipo_venda = 'encomenda' then
      if r.tamanhos_disp is not null and array_length(r.tamanhos_disp, 1) > 0 and not (r.tam = any(r.tamanhos_disp)) then
        raise exception '% sem esse tamanho.', r.nome using errcode = 'P0001';
      end if;
    elsif r.tem_estoque then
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
    insert into public.pedido_itens (pedido_id, item_id, tamanho, qtd, preco_unit, preco_original, nome)
    values (v_id, r.iid, r.tam, r.qtd, v_preco, r.preco, r.nome || case when r.tam <> '' then ' · Tam. ' || r.tam else '' end);
    v_orig  := v_orig  + r.qtd * r.preco;
    v_total := v_total + r.qtd * v_preco;
  end loop;

  delete from public.reservas_carrinho rc
   where (v_ses is not null and rc.sessao_id = v_ses and (rc.cliente_id is null or rc.cliente_id = v_uid))
      or rc.cliente_id = v_uid;

  v_desc := greatest(0, v_orig - v_total);
  select (valor #>> '{}')::numeric into v_meta from public.configuracoes where chave = 'brinde_meta';
  update public.pedidos
     set total = v_total,
         valor_original = v_orig,
         desconto_socio = v_desc,
         brinde = case when v_meta is not null and v_total >= v_meta
                       then (select valor #>> '{}' from public.configuracoes where chave = 'brinde_nome') end
   where pedidos.id = v_id;

  return query select v_id, v_total, v_exp;
end $$;

-- ---------------------------------------------------------------------
-- confirmar_pagamento: não desconta estoque de itens 'encomenda' e salva
-- tipoVenda em retiradas.itens para separar Pronta entrega x Encomenda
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

  if o.status = 'aguardando' and o.origem = 'site' and o.expira_em is not null and o.expira_em <= now() then
    update public.pedidos set status = 'expirado' where id = o.id;
    raise exception 'A reserva de 15 minutos deste pedido expirou.' using errcode = 'P0001';
  end if;
  if o.status <> 'aguardando' then raise exception 'Pedido %: %.', o.id, o.status using errcode = 'P0001'; end if;

  perform 1 from public.estoque e
  join public.pedido_itens pi on pi.item_id = e.item_id and pi.tamanho = e.tamanho
  join public.itens i on i.id = pi.item_id
  where pi.pedido_id = o.id and i.tipo_venda <> 'encomenda'
  order by e.item_id, e.tamanho
  for update of e;

  for r in select pi.*, i.secao, i.tipo_venda, i.validade_meses, i.nome as item_nome,
                  (i.tipo_venda <> 'encomenda' and exists (select 1 from public.estoque e where e.item_id = pi.item_id and e.tamanho = pi.tamanho)) as tem_estoque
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
      v_fis := v_fis || jsonb_build_object(
        'id', case when r.tamanho <> '' then r.item_id || ':' || r.tamanho else r.item_id end,
        'qtd', r.qtd,
        'nome', r.nome,
        'brinde', false,
        'tipoVenda', coalesce(r.tipo_venda, 'estoque')
      );
    end if;
  end loop;

  if o.brinde is not null then
    v_fis := v_fis || jsonb_build_object('id', 'brinde', 'qtd', 1, 'nome', o.brinde, 'brinde', true, 'tipoVenda', 'estoque');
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
-- venda_manual: permite vender itens 'encomenda' sem descontar estoque
-- ---------------------------------------------------------------------
create or replace function public.venda_manual(
  p_item     text,
  p_tamanho  text,
  p_qtd      int,
  p_forma    text,
  p_nome     text,
  p_whatsapp text    default null,
  p_turma    text    default null,
  p_is_socio boolean default false
)
returns public.pedidos
language plpgsql security definer set search_path = ''
as $$
declare
  i       public.itens;
  v_id    text;
  v_disp  int;
  v_tem   boolean;
  v_email text := lower(auth.jwt() ->> 'email');
  v_turma text := nullif(left(regexp_replace(btrim(coalesce(p_turma, '')), '\s+', ' ', 'g'), 60), '');
  v_socio boolean := coalesce(p_is_socio, false);
  v_preco numeric(10,2);
  v_orig  numeric(10,2);
  v_total numeric(10,2);
begin
  if not public.tem_permissao('venda') then raise exception 'Sem permissão.' using errcode = '42501'; end if;
  if p_qtd is null or p_qtd < 1 or p_qtd > 200 then raise exception 'Quantidade inválida.' using errcode = 'P0001'; end if;
  if coalesce(btrim(p_nome), '') = '' then raise exception 'Informe o nome do comprador.' using errcode = 'P0001'; end if;
  if p_forma not in ('Pix','Dinheiro','Cartão','Transferência') then raise exception 'Forma inválida.' using errcode = 'P0001'; end if;
  if v_turma is not null and not public._turma_valida(v_turma) then
    raise exception 'Selecione uma turma válida.' using errcode = 'P0001';
  end if;
  select * into i from public.itens where id = p_item and ativo;
  if not found then raise exception 'Item não encontrado.' using errcode = 'P0002'; end if;
  perform public._expirar();

  if i.tipo_venda = 'encomenda' then
    if i.tamanhos_disp is not null and array_length(i.tamanhos_disp, 1) > 0 and not (coalesce(p_tamanho, '') = any(i.tamanhos_disp)) then
      raise exception 'Tamanho inválido.' using errcode = 'P0001';
    end if;
  else
    select true into v_tem from public.estoque where item_id = p_item and tamanho = coalesce(p_tamanho, '') for update;
    if v_tem then
      select greatest(0, quantidade - public._reservado(item_id, tamanho))::int into v_disp
      from public.estoque where item_id = p_item and tamanho = coalesce(p_tamanho, '');
      if p_qtd > v_disp then raise exception 'Só % disponíveis.', v_disp using errcode = 'P0001'; end if;
    elsif exists (select 1 from public.estoque where item_id = p_item) then
      raise exception 'Tamanho inválido.' using errcode = 'P0001';
    end if;
  end if;

  v_preco := case when v_socio and i.secao <> 'socio' and i.preco_socio > 0 and i.preco_socio < i.preco
                  then i.preco_socio else i.preco end;
  v_orig  := p_qtd * i.preco;
  v_total := p_qtd * v_preco;

  v_id := 'M-' || public._codigo(6);
  insert into public.pedidos (id, nome, whatsapp, turma, is_socio, total, valor_original, desconto_socio, status, origem, forma, registrado_por)
  values (v_id, btrim(p_nome), nullif(regexp_replace(coalesce(p_whatsapp, ''), '\D', '', 'g'), ''),
          v_turma, v_socio, v_total, v_orig, greatest(0, v_orig - v_total),
          'aguardando', 'manual', p_forma, v_email);
  insert into public.pedido_itens (pedido_id, item_id, tamanho, qtd, preco_unit, preco_original, nome)
  values (v_id, p_item, coalesce(p_tamanho, ''), p_qtd, v_preco, i.preco,
          i.nome || case when coalesce(p_tamanho, '') <> '' then ' · Tam. ' || p_tamanho else '' end);
  return public.confirmar_pagamento(v_id, p_forma, null);
end $$;

-- ---------------------------------------------------------------------
-- Permissões explícitas
-- ---------------------------------------------------------------------
revoke execute on function public.confirmar_pagamento(text, text, text) from public, anon, authenticated;
grant  execute on function public.confirmar_pagamento(text, text, text) to service_role;

grant  execute on function public.disponibilidade(text) to anon, authenticated;
grant  execute on function public.reservar_carrinho(text, jsonb) to anon, authenticated;

revoke execute on function public.criar_pedido(jsonb, boolean, text, text) from public, anon;
grant  execute on function public.criar_pedido(jsonb, boolean, text, text) to authenticated;

revoke execute on function public.venda_manual(text, text, int, text, text, text, text, boolean) from public, anon;
grant  execute on function public.venda_manual(text, text, int, text, text, text, text, boolean) to authenticated;

-- ---------------------------------------------------------------------
-- Produtos exemplo da "Coleção Oficial 2027 · Pré-venda" (Sob Encomenda)
-- ---------------------------------------------------------------------
insert into public.itens (id, secao, nome, descricao, preco, preco_socio, custo, desenho, categoria, genero, tipo_venda, colecao, tamanhos_disp, ordem)
values
  ('c27-camisa', 'produto', 'Camisa Oficial 2027',        'Dry fit azul-marinho da nova coleção com escudo do Croco.',          90,  75, 42, 'shirt',   'vestimentas', 'unissex', 'encomenda', 'colecao-2027', array['P','M','G','GG','XG'], 21),
  ('c27-sueter', 'produto', 'Moletom / Suéter 2027',      'Quarter zip azul-marinho flanelado com bordado oficial da atlética.', 160, 135, 88, 'sweater', 'vestimentas', 'unissex', 'encomenda', 'colecao-2027', array['P','M','G','GG','XG'], 22),
  ('c27-samba',  'produto', 'Shorts / Samba-canção 2027', 'Tecido leve com estampa exclusiva do Crocodilo e elástico macio.',     65,  52, 28, 'shorts',  'vestimentas', 'unissex', 'encomenda', 'colecao-2027', array['P','M','G','GG','XG'], 23)
on conflict (id) do update
   set tipo_venda    = excluded.tipo_venda,
       colecao       = excluded.colecao,
       tamanhos_disp = excluded.tamanhos_disp,
       preco_socio   = excluded.preco_socio;
