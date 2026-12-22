-- =====================================================================
-- Modalidades Esportivas, Bateria e Cheerleading (Horários de Treinos)
-- ---------------------------------------------------------------------
-- Salva a grade de modalidades e horários em public.configuracoes sob a
-- chave 'treinos_modalidades' (leitura pública via policy config_ver já
-- existente; escrita restrita à diretoria via RPC security definer).
-- =====================================================================

create or replace function public.salvar_treinos(p_treinos jsonb)
returns jsonb
language plpgsql security definer set search_path = ''
as $$
declare
  v_out     jsonb := '[]'::jsonb;
  v_el      jsonb;
  v_slot    jsonb;
  v_slots   jsonb;
  v_id      text;
  v_cat     text;
  v_nome    text;
  v_naipe   text;
  v_local   text;
  v_resp    text;
  v_obs     text;
  v_dia     text;
  v_hora    text;
  v_idx     int := 0;
  v_sidx    int;
begin
  if not (public.tem_permissao('produtos') or public.tem_permissao('pedidos') or public.tem_permissao('usuarios')) then
    raise exception 'Só a diretoria pode gerenciar os horários de treinos.' using errcode = '42501';
  end if;

  if p_treinos is null or jsonb_typeof(p_treinos) <> 'array' then
    raise exception 'Lista de treinos inválida.' using errcode = 'P0001';
  end if;

  if jsonb_array_length(p_treinos) > 60 then
    raise exception 'Limite máximo de 60 modalidades cadastradas.' using errcode = 'P0001';
  end if;

  for v_el in select value from jsonb_array_elements(p_treinos)
  loop
    v_idx := v_idx + 1;
    if jsonb_typeof(v_el) <> 'object' then
      raise exception 'Modalidade % inválida.', v_idx using errcode = 'P0001';
    end if;

    v_cat := lower(btrim(coalesce(v_el ->> 'categoria', 'esporte')));
    if v_cat not in ('esporte', 'bateria', 'cheer') then
      raise exception 'Categoria inválida na modalidade %.', v_idx using errcode = 'P0001';
    end if;

    v_nome := left(regexp_replace(btrim(coalesce(v_el ->> 'nome', '')), '\s+', ' ', 'g'), 80);
    if v_nome = '' then
      raise exception 'Informe o nome da modalidade no item %.', v_idx using errcode = 'P0001';
    end if;

    v_id := left(regexp_replace(btrim(coalesce(v_el ->> 'id', '')), '[^A-Za-z0-9_-]', '', 'g'), 36);
    if v_id = '' then
      v_id := 'tr-' || v_idx::text;
    end if;

    v_naipe := left(regexp_replace(btrim(coalesce(v_el ->> 'naipe', '')), '\s+', ' ', 'g'), 60);
    v_local := left(regexp_replace(btrim(coalesce(v_el ->> 'local', '')), '\s+', ' ', 'g'), 120);
    v_resp  := left(regexp_replace(btrim(coalesce(v_el ->> 'responsavel', '')), '\s+', ' ', 'g'), 80);
    v_obs   := left(regexp_replace(btrim(coalesce(v_el ->> 'obs', '')), '\s+', ' ', 'g'), 220);

    v_slots := '[]'::jsonb;
    if v_el ? 'horarios' and jsonb_typeof(v_el -> 'horarios') = 'array' then
      if jsonb_array_length(v_el -> 'horarios') > 7 then
        raise exception 'Máximo de 7 horários por modalidade ("%").', v_nome using errcode = 'P0001';
      end if;
      v_sidx := 0;
      for v_slot in select value from jsonb_array_elements(v_el -> 'horarios')
      loop
        v_sidx := v_sidx + 1;
        if jsonb_typeof(v_slot) <> 'object' then
          continue;
        end if;
        v_dia  := left(regexp_replace(btrim(coalesce(v_slot ->> 'dia', '')), '\s+', ' ', 'g'), 40);
        v_hora := left(regexp_replace(btrim(coalesce(v_slot ->> 'hora', '')), '\s+', ' ', 'g'), 40);
        if v_dia <> '' or v_hora <> '' then
          v_slots := v_slots || jsonb_build_object('dia', v_dia, 'hora', v_hora);
        end if;
      end loop;
    end if;

    v_out := v_out || jsonb_build_object(
      'id', v_id,
      'categoria', v_cat,
      'nome', v_nome,
      'naipe', v_naipe,
      'local', v_local,
      'responsavel', v_resp,
      'obs', v_obs,
      'horarios', v_slots
    );
  end loop;

  insert into public.configuracoes (chave, valor)
  values ('treinos_modalidades', v_out)
  on conflict (chave) do update set valor = excluded.valor;

  return v_out;
end $$;

revoke execute on function public.salvar_treinos(jsonb) from public, anon;
grant  execute on function public.salvar_treinos(jsonb) to authenticated;
