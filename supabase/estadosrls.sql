-- =====================================================================
-- Pruebas de seguridad de las tablas de la carta.
--
-- Es UNA sola sentencia (un bloque DO), así funciona igual en el SQL Editor
-- de Supabase, en psql o en la CLI.
--
-- IMPORTANTE: al terminar, el bloque lanza a propósito un "error" cuyo mensaje
-- es el INFORME de resultados (✅ / ❌ por prueba). Es normal y es lo que se
-- espera: lanzar el error cancela todo lo que el bloque insertó, así no queda
-- ningún dato de prueba en tu base.
-- =====================================================================
do $prueba$
declare
  r        record;
  v_filas  int;
  v_res    text;
  v_lineas text[] := '{}';
  v_fallas int := 0;
  v_total  int := 0;
  v_fk     text;
begin
  -- Los usuarios de prueba no existen en auth.users, así que quitamos un momento la FK de
  -- staff_members hacia auth.users. Es seguro: en PostgreSQL el DDL es transaccional y el
  -- "error" final de este bloque la deja exactamente como estaba.
  select conname into v_fk
    from pg_constraint
   where conrelid = 'public.staff_members'::regclass
     and contype = 'f'
     and confrelid = 'auth.users'::regclass;
  if v_fk is not null then
    execute format('alter table public.staff_members drop constraint %I', v_fk);
  end if;

  -- ---- Datos de prueba (se insertan como administrador) ----
  -- Restaurante A = La Tasca de Pepe, B = Demo (ya existen en tu base).
  -- aaaa... = personal de A, bbbb... = personal de B, cccc... = usuario sin restaurante.
  insert into public.staff_members (user_id, restaurant_id) values
    ('aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa', 'a0000000-0000-0000-0000-000000000001'),
    ('bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb', '00000000-0000-0000-0000-000000000001');

  insert into public.categories (id, restaurant_id, name) values
    ('c0000000-0000-0000-0000-00000000000a', 'a0000000-0000-0000-0000-000000000001', 'Categoría de prueba A');

  insert into public.dishes (id, restaurant_id, name, price) values
    ('d0000000-0000-0000-0000-00000000000a', 'a0000000-0000-0000-0000-000000000001', 'Plato de prueba A', 100),
    ('d0000000-0000-0000-0000-00000000000b', '00000000-0000-0000-0000-000000000001', 'Plato de prueba B', 100);

  -- ---- Las pruebas: (nombre, rol, usuario, sentencia, resultado esperado) ----
  --   permitido = se ejecutó y tocó al menos una fila
  --   bloqueado = dio error de permisos/RLS, o el RLS la dejó sin filas
  for r in
    select * from (values
      -- LECTURA: la carta es pública
      ('anon puede leer platos',       'anon', null, 'select * from public.dishes',      'permitido'),
      ('anon puede leer categorías',   'anon', null, 'select * from public.categories',  'permitido'),
      ('anon puede leer restaurantes', 'anon', null, 'select * from public.restaurants', 'permitido'),

      -- ESCRITURA: cliente sin login
      ('anon NO puede cambiar un precio',   'anon', null, $q$update public.dishes set price = 1 where id = 'd0000000-0000-0000-0000-00000000000a'$q$, 'bloqueado'),
      ('anon NO puede crear platos',        'anon', null, $q$insert into public.dishes (restaurant_id, name, price) values ('a0000000-0000-0000-0000-000000000001','x',1)$q$, 'bloqueado'),
      ('anon NO puede borrar platos',       'anon', null, $q$delete from public.dishes where id = 'd0000000-0000-0000-0000-00000000000a'$q$, 'bloqueado'),
      ('anon NO puede editar restaurantes', 'anon', null, $q$update public.restaurants set name = 'hackeado'$q$, 'bloqueado'),

      -- ESCRITURA: con sesión pero sin restaurante (cubre también a invitados anónimos)
      ('sin restaurante NO puede cambiar precios', 'authenticated', 'cccccccc-cccc-cccc-cccc-cccccccccccc', $q$update public.dishes set price = 1$q$, 'bloqueado'),
      ('sin restaurante NO puede crear platos',    'authenticated', 'cccccccc-cccc-cccc-cccc-cccccccccccc', $q$insert into public.dishes (restaurant_id, name, price) values ('a0000000-0000-0000-0000-000000000001','x',1)$q$, 'bloqueado'),

      -- ESCRITURA: personal del restaurante A
      ('personal A SÍ puede editar un plato de A',      'authenticated', 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa', $q$update public.dishes set price = 150 where id = 'd0000000-0000-0000-0000-00000000000a'$q$, 'permitido'),
      ('personal A SÍ puede crear un plato en A',       'authenticated', 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa', $q$insert into public.dishes (restaurant_id, name, price) values ('a0000000-0000-0000-0000-000000000001','nuevo',1)$q$, 'permitido'),
      ('personal A SÍ puede crear una categoría en A',  'authenticated', 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa', $q$insert into public.categories (restaurant_id, name) values ('a0000000-0000-0000-0000-000000000001','nueva')$q$, 'permitido'),
      ('personal A SÍ puede borrar un plato de A',      'authenticated', 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa', $q$delete from public.dishes where id = 'd0000000-0000-0000-0000-00000000000a'$q$, 'permitido'),
      ('personal A SÍ puede editar su restaurante',     'authenticated', 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa', $q$update public.restaurants set name = 'La Tasca' where id = 'a0000000-0000-0000-0000-000000000001'$q$, 'permitido'),

      -- AISLAMIENTO: el personal de A no toca nada de B
      ('personal A NO puede editar un plato de B',   'authenticated', 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa', $q$update public.dishes set price = 1 where id = 'd0000000-0000-0000-0000-00000000000b'$q$, 'bloqueado'),
      ('personal A NO puede borrar un plato de B',   'authenticated', 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa', $q$delete from public.dishes where id = 'd0000000-0000-0000-0000-00000000000b'$q$, 'bloqueado'),
      ('personal A NO puede crear un plato en B',    'authenticated', 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa', $q$insert into public.dishes (restaurant_id, name, price) values ('00000000-0000-0000-0000-000000000001','intruso',1)$q$, 'bloqueado'),
      ('personal B NO puede mover un plato suyo a A','authenticated', 'bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb', $q$update public.dishes set restaurant_id = 'a0000000-0000-0000-0000-000000000001' where id = 'd0000000-0000-0000-0000-00000000000b'$q$, 'bloqueado'),
      ('personal A NO puede editar el restaurante B','authenticated', 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa', $q$update public.restaurants set name = 'x' where id = '00000000-0000-0000-0000-000000000001'$q$, 'bloqueado'),
      ('personal A NO puede borrar restaurantes',    'authenticated', 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa', $q$delete from public.restaurants where id = 'a0000000-0000-0000-0000-000000000001'$q$, 'bloqueado'),

      -- MESAS
      ('anon NO puede crear mesas',            'anon',          null, $q$insert into public.tables (restaurant_id, table_number) values ('a0000000-0000-0000-0000-000000000001','99')$q$, 'bloqueado'),
      ('personal A SÍ puede crear mesas en A', 'authenticated', 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa', $q$insert into public.tables (restaurant_id, table_number) values ('a0000000-0000-0000-0000-000000000001','99')$q$, 'permitido'),
      ('personal A NO puede crear mesas en B', 'authenticated', 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa', $q$insert into public.tables (restaurant_id, table_number) values ('00000000-0000-0000-0000-000000000001','99')$q$, 'bloqueado'),

      -- PERSONAL (staff_members)
      ('anon NO puede ver al personal',               'anon',          null, 'select * from public.staff_members', 'bloqueado'),
      ('personal A NO ve las filas de personal de B', 'authenticated', 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa', $q$select * from public.staff_members where restaurant_id = '00000000-0000-0000-0000-000000000001'$q$, 'bloqueado'),
      ('personal A SÍ ve su propia fila',             'authenticated', 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa', $q$select * from public.staff_members where restaurant_id = 'a0000000-0000-0000-0000-000000000001'$q$, 'permitido'),
      ('cualquiera NO puede hacerse personal',        'authenticated', 'cccccccc-cccc-cccc-cccc-cccccccccccc', $q$insert into public.staff_members (user_id, restaurant_id) values ('cccccccc-cccc-cccc-cccc-cccccccccccc','a0000000-0000-0000-0000-000000000001')$q$, 'bloqueado')
    ) as t(prueba, rol, uid, sentencia, esperado)
  loop
    -- Nos "disfrazamos" del rol y usuario de la prueba
    execute format('set local role %I', r.rol);
    perform set_config('request.jwt.claims',
                       case when r.uid is null then '' else json_build_object('sub', r.uid, 'role', r.rol)::text end,
                       true);
    begin
      execute r.sentencia;
      get diagnostics v_filas = row_count;
      v_res := case when v_filas > 0 then 'permitido' else 'bloqueado' end;
    exception when others then
      v_res := 'bloqueado';
    end;
    reset role;
    perform set_config('request.jwt.claims', '', true);

    v_total := v_total + 1;
    if v_res = r.esperado then
      v_lineas := v_lineas || ('✅ ' || r.prueba);
    else
      v_fallas := v_fallas + 1;
      v_lineas := v_lineas || ('❌ FALLA: ' || r.prueba || ' (esperado ' || r.esperado || ', obtuvo ' || v_res || ')');
    end if;
  end loop;

  -- Informe: el "error" es el informe y además cancela los datos de prueba.
  raise exception E'\n\n=== INFORME RLS (este mensaje es normal, no se guardó nada) ===\n%\n\n%\n',
    case when v_fallas = 0 then format('✅ %s de %s pruebas correctas', v_total, v_total)
         else format('❌ FALLARON %s de %s pruebas', v_fallas, v_total) end,
    array_to_string(v_lineas, E'\n');
end
$prueba$;