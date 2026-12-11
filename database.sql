-- Esquema inicial para Supabase. Ejecutar desde SQL Editor.
create table if not exists public.productos (
  id uuid primary key default gen_random_uuid(),
  codigo text not null unique,
  nombre text not null,
  precio_costo numeric(12,2) not null default 0 check (precio_costo >= 0),
  precio_venta numeric(12,2) not null default 0 check (precio_venta >= 0),
  stock integer not null default 0 check (stock >= 0)
);

create table if not exists public.ventas (
  id uuid primary key default gen_random_uuid(),
  fecha timestamptz not null default now(),
  total numeric(12,2) not null check (total >= 0),
  metodo_pago text not null check (metodo_pago in ('Efectivo', 'Nequi', 'Bancolombia', 'Datáfono'))
);

create table if not exists public.detalle_ventas (
  id uuid primary key default gen_random_uuid(),
  venta_id uuid not null references public.ventas(id) on delete cascade,
  producto_id uuid not null references public.productos(id),
  cantidad integer not null check (cantidad > 0),
  subtotal numeric(12,2) not null check (subtotal >= 0)
);

alter table public.productos enable row level security;
alter table public.ventas enable row level security;
alter table public.detalle_ventas enable row level security;

drop policy if exists "Acceso autenticado a productos" on public.productos;
create policy "Acceso autenticado a productos" on public.productos
  for all using (auth.role() = 'authenticated')
  with check (auth.role() = 'authenticated');

drop policy if exists "Acceso autenticado a ventas" on public.ventas;
create policy "Acceso autenticado a ventas" on public.ventas
  for all using (auth.role() = 'authenticated')
  with check (auth.role() = 'authenticated');

drop policy if exists "Acceso autenticado a detalle_ventas" on public.detalle_ventas;
create policy "Acceso autenticado a detalle_ventas" on public.detalle_ventas
  for all using (auth.role() = 'authenticated')
  with check (auth.role() = 'authenticated');

-- Registra una venta completa en una sola transacción y evita vender stock concurrentemente.
create or replace function public.registrar_venta(p_metodo_pago text, p_items jsonb)
returns uuid
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_venta_id uuid := gen_random_uuid();
  v_total numeric(12,2) := 0;
  v_item record;
  v_precio numeric(12,2);
  v_stock integer;
begin
  if auth.uid() is null then
    raise exception 'Se requiere una sesión autenticada';
  end if;
  if p_metodo_pago not in ('Efectivo', 'Nequi', 'Bancolombia', 'Datáfono') then
    raise exception 'Método de pago no válido';
  end if;
  if jsonb_typeof(p_items) is distinct from 'array' or jsonb_array_length(p_items) = 0 then
    raise exception 'La venta debe incluir productos';
  end if;

  for v_item in
    select producto_id, sum(cantidad)::integer as cantidad
    from jsonb_to_recordset(p_items) as x(producto_id uuid, cantidad integer)
    group by producto_id
    order by producto_id
  loop
    if v_item.producto_id is null or v_item.cantidad is null or v_item.cantidad <= 0 then
      raise exception 'Producto o cantidad no válidos';
    end if;
    select precio_venta, stock into v_precio, v_stock
    from public.productos where id = v_item.producto_id for update;
    if not found then
      raise exception 'Uno de los productos ya no existe';
    end if;
    if v_stock < v_item.cantidad then
      raise exception 'Stock insuficiente para el producto %', v_item.producto_id;
    end if;
    v_total := v_total + v_precio * v_item.cantidad;
  end loop;

  insert into public.ventas (id, total, metodo_pago)
  values (v_venta_id, v_total, p_metodo_pago);

  for v_item in
    select producto_id, sum(cantidad)::integer as cantidad
    from jsonb_to_recordset(p_items) as x(producto_id uuid, cantidad integer)
    group by producto_id
    order by producto_id
  loop
    select precio_venta into v_precio from public.productos where id = v_item.producto_id;
    insert into public.detalle_ventas (venta_id, producto_id, cantidad, subtotal)
    values (v_venta_id, v_item.producto_id, v_item.cantidad, v_precio * v_item.cantidad);
    update public.productos set stock = stock - v_item.cantidad where id = v_item.producto_id;
  end loop;

  return v_venta_id;
end;
$$;

revoke all on function public.registrar_venta(text, jsonb) from public;
grant execute on function public.registrar_venta(text, jsonb) to authenticated;
