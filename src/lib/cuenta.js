import { supabase } from '$lib/supabase';

// Cada unidad pedida es una fila en session_items, y quién participa
// en ella son filas en item_splits (siempre incluye a quien la pidió).

export async function pedirPlato({ sessionId, plato, guestId }) {
  const { data: item, error } = await supabase
    .from('session_items')
    .insert({
      session_id: sessionId,
      dish_id: plato.id,
      quantity: 1,
      unit_price: plato.price, // precio congelado al momento de pedir
      added_by: guestId
    })
    .select('id')
    .single();
  if (error) throw error;

  const { error: errSplit } = await supabase
    .from('item_splits')
    .insert({ session_item_id: item.id, guest_id: guestId, share_proportion: 1 });

  if (errSplit) {
    // Evita dejar un plato sin participantes
    await supabase.from('session_items').delete().eq('id', item.id);
    throw errSplit;
  }
}

export async function agregarPersona(itemId, guestId) {
  const { error } = await supabase
    .from('item_splits')
    .insert({ session_item_id: itemId, guest_id: guestId, share_proportion: 1 });
  // 23505 = ya estaba en el plato (por doble toque), no es un error real
  if (error && error.code !== '23505') throw error;
}

export async function quitarPersona(itemId, guestId) {
  const { error } = await supabase
    .from('item_splits')
    .delete()
    .eq('session_item_id', itemId)
    .eq('guest_id', guestId);
  if (error) throw error;
}

export async function quitarPlato(itemId) {
  const { error } = await supabase.from('session_items').delete().eq('id', itemId);
  if (error) throw error;
}