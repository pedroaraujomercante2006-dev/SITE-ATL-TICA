-- =====================================================================
-- Turma do aluno e histórico imutável de desconto Sócio Croco no pedido
-- ---------------------------------------------------------------------
-- Salva a turma no perfil e no pedido, além de gravar no próprio pedido
-- se o preço de sócio foi aplicado (is_socio), o valor original e o
-- desconto concedido, preservando o histórico do relatório mesmo se o
-- plano do aluno expirar depois.
--
-- Roda DEPOIS de 20261216190000_criar_pedido_so_logado.sql.
-- =====================================================================

alter table public.perfis
  add column if not exists turma text check (turma is null or char_length(btrim(turma)) <= 40);

alter table public.pedidos
  add column if not exists turma          text check (turma is null or char_length(btrim(turma)) <= 40),
  add column if not exists is_socio       boolean       not null default false,
  add column if not exists valor_original numeric(10,2),
  add column if not exists desconto_socio numeric(10,2) not null default 0;

alter table public.pedido_itens
  add column if not exists preco_original numeric(10,2);

comment on column public.perfis.turma is 'Turma informada pelo aluno (ex.: Turma 54).';
comment on column public.pedidos.turma is 'Snapshot da turma do comprador no momento da compra.';
comment on column public.pedidos.is_socio is 'Indica se o comprador tinha desconto de Sócio Croco ativo no momento do pedido.';
comment on column public.pedidos.valor_original is 'Valor total sem desconto de sócio no momento do pedido.';
comment on column public.pedidos.desconto_socio is 'Desconto total aplicado por ser Sócio Croco no pedido.';

-- ---------------------------------------------------------------------
-- criar_pedido: salva turma + snapshot histórico de sócio e desconto
-- ---------------------------------------------------------------------
drop function if exists public.criar_pedido(jsonb, boolean, text);
drop function if exists public.criar_pedido(jsonb, boolean, text, text);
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

  v_turma := nullif(left(regexp_replace(btrim(coalesce(p_turma, v_perf.turma, '')), '\s+', ' ', 'g'), 40), '');
  if p_turma is not null and v_turma is distinct from v_perf.turma then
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

  -- desconto de sócio decidido exclusivamente no servidor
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
-- venda_manual: permite registrar turma e preço de sócio na venda presencial
-- ---------------------------------------------------------------------
drop function if exists public.venda_manual(text, text, int, text, text, text);
drop function if exists public.venda_manual(text, text, int, text, text, text, text, boolean);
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
  v_turma text := nullif(left(regexp_replace(btrim(coalesce(p_turma, '')), '\s+', ' ', 'g'), 40), '');
  v_socio boolean := coalesce(p_is_socio, false);
  v_preco numeric(10,2);
  v_orig  numeric(10,2);
  v_total numeric(10,2);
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
-- Permissões explícitas (apenas usuários autenticados; venda_manual
-- valida tem_permissao('venda') internamente)
-- ---------------------------------------------------------------------
revoke execute on function public.criar_pedido(jsonb, boolean, text, text) from public, anon;
grant  execute on function public.criar_pedido(jsonb, boolean, text, text) to authenticated;

revoke execute on function public.venda_manual(text, text, int, text, text, text, text, boolean) from public, anon;
grant  execute on function public.venda_manual(text, text, int, text, text, text, text, boolean) to authenticated;
