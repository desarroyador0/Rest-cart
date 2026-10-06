// Lógica pura de la cuenta (sin Supabase), para poder probarla sola.
// Todo se calcula en centavos para que la suma siempre coincida con el total.

export function formatPrecio(valor) {
  const n = Number(valor);
  if (Number.isNaN(n)) return '';
  return '$' + n.toLocaleString('es', { minimumFractionDigits: 0, maximumFractionDigits: 2 });
}

export const aCentavos = (valor) => Math.round(Number(valor) * 100);
export const formatCentavos = (c) => formatPrecio(c / 100);

export function totalItemCentavos(item) {
  return aCentavos(item.unit_price) * Number(item.quantity ?? 1);
}

/**
 * Reparte el precio de un plato entre sus participantes (item.item_splits).
 * El sobrante del redondeo se lo queda quien pidió el plato.
 * Devuelve Map(guestId -> centavos).
 */
export function repartirItem(item) {
  const partes = new Map();
  const ids = [...new Set((item.item_splits ?? []).map((s) => s.guest_id))];
  if (ids.length === 0) return partes;

  const total = totalItemCentavos(item);
  const base = Math.floor(total / ids.length);
  const resto = total - base * ids.length;
  const receptor = ids.includes(item.added_by) ? item.added_by : ids[0];

  for (const id of ids) partes.set(id, base + (id === receptor ? resto : 0));
  return partes;
}

export function totalesPorInvitado(items) {
  const totales = new Map();
  for (const item of items) {
    for (const [id, c] of repartirItem(item)) totales.set(id, (totales.get(id) ?? 0) + c);
  }
  return totales;
}

export const totalMesaCentavos = (items) =>
  items.reduce((acc, item) => acc + totalItemCentavos(item), 0);

/**
 * Agrupa platos iguales para mostrarlos como "2× Flan".
 * Solo se agrupan los que cumplen puedeAgrupar(item) y tienen plato en la carta; el resto
 * queda como fila suelta. Dos platos son "iguales" si tienen el mismo plato, el mismo
 * dueño y el mismo precio. Conserva el orden: cada grupo queda donde está su unidad más nueva.
 * Devuelve [{ clave, items: [...] }]
 */
export function agruparIguales(items, puedeAgrupar) {
  const filas = [];
  const porClave = new Map();

  for (const item of items) {
    if (!item.dish_id || !puedeAgrupar(item)) {
      filas.push({ clave: item.id, items: [item] });
      continue;
    }
    const clave = `${item.dish_id}|${item.added_by}|${item.unit_price}`;
    let fila = porClave.get(clave);
    if (!fila) {
      fila = { clave, items: [] };
      porClave.set(clave, fila);
      filas.push(fila);
    }
    fila.items.push(item);
  }
  return filas;
}