-- =====================================================================
-- A.A.A.M.U. — Titular obrigatório por ingresso + vínculo automático
-- na conta do destinatário + dados do comprador para Diretoria/PDF
-- =====================================================================

-- 1) Colunas de titulares nos pedidos e nos ingressos emitidos
alter table public.pedidos
  add column if not exists dados_titulares jsonb not null default '[]'::jsonb;

alter table public.ingressos
  add column if not exists email_titular text,
  add column if not exists telefone_titular text,
  add column if not exists titular_id uuid references auth.users(id) on delete set null,
  add column if not exists comprador_nome text,
  add column if not exists comprador_email text;

create index if not exists ingressos_titular_id_idx
  on public.ingressos (titular_id)
  where titular_id is not null;

create index if not exists ingressos_email_titular_idx
  on public.ingressos (lower(email_titular))
  where email_titular is not null;

-- Preenche metadados para ingressos já emitidos anteriormente
update public.ingressos i
   set comprador_nome  = coalesce(i.comprador_nome, p.nome),
       comprador_email = coalesce(i.comprador_email, p.email),
       email_titular   = coalesce(i.email_titular, p.email),
       titular_id      = coalesce(i.titular_id, i.cliente_id)
  from public.pedidos p
 where p.id = i.pedido_id
   and (i.comprador_nome is null
     or i.comprador_email is null
     or i.email_titular is null
     or i.titular_id is null);

-- 2) RLS de ingressos: quem comprou OU o titular (por titular_id ou e-mail da conta)
--    vê o ingresso automaticamente em Minha conta
drop policy if exists ingressos_ver on public.ingressos;
create policy ingressos_ver on public.ingressos for select to authenticated
  using (
    cliente_id = (select auth.uid())
    or titular_id = (select auth.uid())
    or (
      email_titular is not null
      and lower(email_titular) = lower(coalesce((select auth.jwt() ->> 'email'), ''))
    )
    or (select public.tem_permissao('pedidos'))
    or (select public.tem_permissao('portaria'))
  );

-- 3) criar_pedido: exige e valida nome completo, e-mail e telefone para cada ingresso
drop function if exists public.criar_pedido(jsonb, boolean, text, text);

create or replace function public.criar_pedido(
  p_itens        jsonb,
  p_avisar_whats boolean default false,
  p_sessao       text    default null,
  p_turma        text    default null,
  p_titulares    jsonb   default '[]'::jsonb
)
returns table (id text, total numeric, expira_em timestamptz)
language plpgsql security definer set search_path = ''
as $$
declare
  v_uid      uuid := auth.uid();
  v_ses      text := case when p_sessao ~ '^[A-Za-z0-9_-]{16,64}$' then p_sessao else null end;
  v_perf     public.perfis;
  v_id       text;
  v_min      int;
  v_total    numeric(10,2) := 0;
  v_orig     numeric(10,2) := 0;
  v_desc     numeric(10,2) := 0;
  v_exp      timestamptz;
  v_prev     timestamptz;
  v_socio    boolean;
  v_preco    numeric(10,2);
  v_meta     numeric;
  v_turma    text;
  v_disp     int;
  v_tk_total int := 0;
  v_tits     jsonb := '[]'::jsonb;
  v_h        jsonb;
  v_h_nome   text;
  v_h_email  text;
  v_h_tel    text;
  v_h_iid    text;
  k          int;
  r          record;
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
    if r.secao = 'ingresso' then
      v_tk_total := v_tk_total + r.qtd;
    end if;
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

  if v_tk_total > 0 then
    if p_titulares is null or jsonb_typeof(p_titulares) <> 'array' or jsonb_array_length(p_titulares) < v_tk_total then
      raise exception 'Informe nome completo, e-mail e telefone do titular para cada ingresso.' using errcode = 'P0001';
    end if;
    for k in 0..(v_tk_total - 1) loop
      v_h := p_titulares -> k;
      if v_h is null or jsonb_typeof(v_h) <> 'object' then
        raise exception 'Dados inválidos para o titular do ingresso %.', k + 1 using errcode = 'P0001';
      end if;
      v_h_iid   := left(btrim(coalesce(v_h ->> 'item_id', '')), 80);
      v_h_nome  := left(regexp_replace(btrim(coalesce(v_h ->> 'nome', '')), '\s+', ' ', 'g'), 120);
      v_h_email := lower(left(btrim(coalesce(v_h ->> 'email', '')), 160));
      v_h_tel   := regexp_replace(coalesce(v_h ->> 'telefone', ''), '\D', '', 'g');
      if v_h_nome = '' or array_length(regexp_split_to_array(v_h_nome, '\s+'), 1) < 2 then
        raise exception 'Ingresso %: informe nome e sobrenome do titular.', k + 1 using errcode = 'P0001';
      end if;
      if v_h_email !~ '^[^\s@]+@[^\s@]+\.[^\s@]+$' then
        raise exception 'Ingresso %: informe um e-mail válido para o titular.', k + 1 using errcode = 'P0001';
      end if;
      if length(v_h_tel) < 10 or length(v_h_tel) > 11 then
        raise exception 'Ingresso %: informe o telefone com DDD do titular.', k + 1 using errcode = 'P0001';
      end if;
      v_tits := v_tits || jsonb_build_object(
        'item_id',  v_h_iid,
        'nome',     v_h_nome,
        'email',    v_h_email,
        'telefone', v_h_tel
      );
    end loop;
  end if;

  delete from public.reservas_carrinho rc
   where (v_ses is not null and rc.sessao_id = v_ses and (rc.cliente_id is null or rc.cliente_id = v_uid))
      or rc.cliente_id = v_uid;

  v_desc := greatest(0, v_orig - v_total);
  select (valor #>> '{}')::numeric into v_meta from public.configuracoes where chave = 'brinde_meta';
  update public.pedidos
     set total = v_total,
         valor_original = v_orig,
         desconto_socio = v_desc,
         dados_titulares = v_tits,
         brinde = case when v_meta is not null and v_total >= v_meta
                       then (select valor #>> '{}' from public.configuracoes where chave = 'brinde_nome') end
   where pedidos.id = v_id;

  return query select v_id, v_total, v_exp;
end $$;

revoke all on function public.criar_pedido(jsonb, boolean, text, text, jsonb) from public, anon;
grant execute on function public.criar_pedido(jsonb, boolean, text, text, jsonb) to authenticated;

-- 4) confirmar_pagamento: emite cada ingresso com os dados do titular e
--    vincula titular_id automaticamente se o e-mail já tiver conta no site
create or replace function public.confirmar_pagamento(
  p_pedido text,
  p_forma  text default 'Pix',
  p_ref    text default null
)
returns public.pedidos
language plpgsql security definer set search_path = ''
as $$
declare
  o           public.pedidos;
  r           record;
  k           int;
  v_val       date;
  v_hoje      date := (now() at time zone 'America/Sao_Paulo')::date;
  v_fis       jsonb := '[]'::jsonb;
  v_h         jsonb;
  v_h_nome    text;
  v_h_email   text;
  v_h_tel     text;
  v_tit_uid   uuid;
  v_seq       int := 0;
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
        v_h := null;
        if o.dados_titulares is not null and jsonb_typeof(o.dados_titulares) = 'array' then
          select elem into v_h
            from (
              select elem, row_number() over (order by ord) as rn
                from jsonb_array_elements(o.dados_titulares) with ordinality as t(elem, ord)
               where coalesce(elem ->> 'item_id', '') = r.item_id
            ) s
           where s.rn = k;
          if v_h is null then
            v_h := o.dados_titulares -> v_seq;
          end if;
        end if;
        v_seq := v_seq + 1;

        v_h_nome  := coalesce(nullif(btrim(coalesce(v_h ->> 'nome', '')), ''), o.nome);
        v_h_email := lower(coalesce(nullif(btrim(coalesce(v_h ->> 'email', '')), ''), o.email));
        v_h_tel   := nullif(regexp_replace(coalesce(v_h ->> 'telefone', o.whatsapp, ''), '\D', '', 'g'), '');

        v_tit_uid := null;
        if v_h_email is not null and v_h_email <> '' then
          select u.id into v_tit_uid
            from auth.users u
           where lower(u.email) = v_h_email
           limit 1;
        end if;
        if v_tit_uid is null and (v_h_email is null or v_h_email = lower(coalesce(o.email, ''))) then
          v_tit_uid := o.cliente_id;
        end if;

        insert into public.ingressos (
          codigo, pedido_id, cliente_id, titular_id, item_id,
          nome, email_titular, telefone_titular,
          comprador_nome, comprador_email, evento
        )
        values (
          'ING-' || public._codigo(16), o.id, o.cliente_id, v_tit_uid, r.item_id,
          v_h_nome, v_h_email, v_h_tel,
          o.nome, lower(coalesce(o.email, '')), r.nome
        );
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

revoke all on function public.confirmar_pagamento(text, text, text) from public, anon, authenticated;
