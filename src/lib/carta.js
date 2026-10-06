import { supabase } from '$lib/supabase';

export { formatPrecio } from './reparto.js';

/**
 * Carga platos y categorías (del restaurante indicado) y devuelve los platos agrupados por categoría:
 * [{ id, nombre, platos: [...] }]
 * Los platos sin categoría van al final, en el grupo "Otros".
 */
export async function cargarCarta(restaurantId) {
  let consultaCategorias = supabase.from('categories').select('*');
  let consultaPlatos = supabase.from('dishes').select('*').order('name');

  // Cada mesa pertenece a un restaurante: solo mostramos su carta
  if (restaurantId) {
    consultaCategorias = consultaCategorias.eq('restaurant_id', restaurantId);
    consultaPlatos = consultaPlatos.eq('restaurant_id', restaurantId);
  }

  const [resCategorias, resPlatos] = await Promise.all([consultaCategorias, consultaPlatos]);

  if (resPlatos.error) throw resPlatos.error;

  // Si las categorías fallan, la carta igual se muestra (todo en "Otros")
  if (resCategorias.error) {
    console.error('Error al cargar categorías:', resCategorias.error.message);
  }

  const categorias = (resCategorias.data ?? []).sort(
    (a, b) =>
      (a.display_order ?? 0) - (b.display_order ?? 0) ||
      String(a.name).localeCompare(String(b.name))
  );

  const platos = resPlatos.data ?? [];
  const grupos = [];

  for (const cat of categorias) {
    const delGrupo = platos.filter((p) => p.category_id === cat.id);
    if (delGrupo.length) grupos.push({ id: cat.id, nombre: cat.name, platos: delGrupo });
  }

  const idsConocidos = new Set(categorias.map((c) => c.id));
  const otros = platos.filter((p) => !p.category_id || !idsConocidos.has(p.category_id));
  if (otros.length) grupos.push({ id: 'otros', nombre: 'Otros', platos: otros });

  return grupos;
}