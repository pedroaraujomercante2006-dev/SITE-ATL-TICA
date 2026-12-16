-- =====================================================================
-- Fila de Entregas do Plantão (confirmar/desfazer) e Próximo Plantão
-- ---------------------------------------------------------------------
-- 1. confirmar_entrega_pedido: marca o pedido físico pago como entregue
--    (cria o registro em retiradas caso seja um pedido antigo sem passe).
-- 2. desfazer_retirada: reverte uma entrega marcada por engano sem
--    alterar pedidos, estoque nem lançamentos financeiros.
-- 3. salvar_proximo_plantao: permite que a diretoria (Produtos, Pedidos
--    ou Presidência) configure a data, horário e local do próximo plantão
--    em public.configuracoes (leitura pública para exibir no checkout).
--
-- Roda DEPOIS de 20261216150000_socio_brinde_retirada.sql.
-- =====================================================================

-- ---------------------------------------------------------------------
-- Confirmar entrega de um pedido físico no plantão
-- ---------------------------------------------------------------------
create or replace function public.confirmar_entrega_pedido(p_pedido text)
returns jsonb
language plpgsql security definer set search_path = ''
as $$
declare
  v_quem text := lower(auth.jwt() ->> 'email');
  v_ref  text := btrim(coalesce(p_pedido, ''));
  p      public.retiradas;
  o      public.pedidos;
  v_fis  jsonb := '[]'::jsonb;
  r      record;
begin
  if not (public.tem_permissao('pedidos') or public.tem_permissao('portaria')) then
    raise exception 'Sem permissão para confirmar entregas.' using errcode = '42501';
  end if;
  if v_ref = '' then
    raise exception 'Informe o pedido ou código de retirada.' using errcode = 'P0001';
  end if;

  update public.retiradas
     set status = 'retirado',
         retirado_em = now(),
         entregue_por = v_quem
   where (codigo = upper(v_ref) or pedido_id = v_ref)
     and status = 'pronto'
  returning * into p;

  if found then
    return jsonb_build_object(
      'resultado', 'retirada',
      'codigo', p.codigo,
      'pedido', p.pedido_id,
      'nome', p.nome,
      'retirado_em', p.retirado_em
    );
  end if;

  select * into p from public.retiradas where codigo = upper(v_ref) or pedido_id = v_ref;
  if found then
    return jsonb_build_object(
      'resultado', 'retirado',
      'codigo', p.codigo,
      'pedido', p.pedido_id,
      'nome', p.nome,
      'retirado_em', p.retirado_em
    );
  end if;

  -- Fallback para pedidos pagos antigos com produtos físicos sem linha prévia em retiradas
  select * into o from public.pedidos where id = v_ref and status = 'pago';
  if not found then
    raise exception 'Pedido pago não encontrado.' using errcode = 'P0002';
  end if;

  for r in
    select pi.item_id, pi.tamanho, pi.qtd, pi.nome
      from public.pedido_itens pi
      join public.itens i on i.id = pi.item_id
     where pi.pedido_id = o.id and i.secao = 'produto'
     order by pi.item_id, pi.tamanho
  loop
    v_fis := v_fis || jsonb_build_object(
      'id', case when r.tamanho <> '' then r.item_id || ':' || r.tamanho else r.item_id end,
      'qtd', r.qtd,
      'nome', r.nome,
      'brinde', false
    );
  end loop;

  if o.brinde is not null then
    v_fis := v_fis || jsonb_build_object('id', 'brinde', 'qtd', 1, 'nome', o.brinde, 'brinde', true);
  end if;

  if jsonb_array_length(v_fis) = 0 then
    raise exception 'Este pedido não possui produtos físicos para entrega.' using errcode = 'P0001';
  end if;

  insert into public.retiradas (codigo, pedido_id, cliente_id, nome, itens, status, retirado_em, entregue_por)
  values ('RET-' || public._codigo(14), o.id, o.cliente_id, o.nome, v_fis, 'retirado', now(), v_quem)
  returning * into p;

  return jsonb_build_object(
    'resultado', 'retirada',
    'codigo', p.codigo,
    'pedido', p.pedido_id,
    'nome', p.nome,
    'retirado_em', p.retirado_em
  );
end $$;

-- ---------------------------------------------------------------------
-- Desfazer entrega marcada por engano (volta para "pronto")
-- ---------------------------------------------------------------------
create or replace function public.desfazer_retirada(p_ref text)
returns jsonb
language plpgsql security definer set search_path = ''
as $$
declare
  v_ref text := btrim(coalesce(p_ref, ''));
  p     public.retiradas;
begin
  if not (public.tem_permissao('pedidos') or public.tem_permissao('portaria')) then
    raise exception 'Sem permissão para desfazer entregas.' using errcode = '42501';
  end if;
  if v_ref = '' then
    raise exception 'Informe o pedido ou código de retirada.' using errcode = 'P0001';
  end if;

  update public.retiradas
     set status = 'pronto',
         retirado_em = null,
         entregue_por = null
   where (codigo = upper(v_ref) or pedido_id = v_ref)
     and status = 'retirado'
  returning * into p;

  if not found then
    return jsonb_build_object('resultado', 'nao_alterado');
  end if;

  return jsonb_build_object(
    'resultado', 'desfeito',
    'codigo', p.codigo,
    'pedido', p.pedido_id,
    'nome', p.nome
  );
end $$;

-- ---------------------------------------------------------------------
-- Configuração do Próximo Plantão de Entrega (somente diretoria)
-- ---------------------------------------------------------------------
create or replace function public.salvar_proximo_plantao(
  p_data    text default null,
  p_horario text default null,
  p_local   text default null
)
returns jsonb
language plpgsql security definer set search_path = ''
as $$
declare
  v_data    text := nullif(btrim(coalesce(p_data, '')), '');
  v_horario text := left(regexp_replace(btrim(coalesce(p_horario, '')), '\s+', ' ', 'g'), 60);
  v_local   text := left(regexp_replace(btrim(coalesce(p_local, '')), '\s+', ' ', 'g'), 120);
  v_val     jsonb;
begin
  if not (public.tem_permissao('produtos') or public.tem_permissao('pedidos') or public.tem_permissao('usuarios')) then
    raise exception 'Só a diretoria pode configurar o próximo plantão.' using errcode = '42501';
  end if;

  if v_data is not null then
    if v_data !~ '^\d{4}-\d{2}-\d{2}$' then
      raise exception 'Data do plantão inválida.' using errcode = 'P0001';
    end if;
    -- valida se a data existe no calendário
    perform v_data::date;
  end if;

  -- salva apenas dados públicos do agendamento (sem expor e-mail interno)
  v_val := jsonb_build_object(
    'data', coalesce(v_data, ''),
    'horario', v_horario,
    'local', v_local,
    'atualizado_em', to_char(now() at time zone 'UTC', 'YYYY-MM-DD"T"HH24:MI:SS"Z"')
  );

  insert into public.configuracoes (chave, valor)
  values ('proximo_plantao', v_val)
  on conflict (chave) do update set valor = excluded.valor;

  return v_val;
end $$;

-- ---------------------------------------------------------------------
-- Permissões explícitas
-- ---------------------------------------------------------------------
revoke execute on function public.confirmar_entrega_pedido(text) from public, anon;
grant  execute on function public.confirmar_entrega_pedido(text) to authenticated;

revoke execute on function public.desfazer_retirada(text) from public, anon;
grant  execute on function public.desfazer_retirada(text) to authenticated;

revoke execute on function public.salvar_proximo_plantao(text, text, text) from public, anon;
grant  execute on function public.salvar_proximo_plantao(text, text, text) to authenticated;
