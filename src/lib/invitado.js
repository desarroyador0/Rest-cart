// Lo que recordamos en este dispositivo (localStorage, sobrevive a cerrar la pestaña):
//  - la mesa que se escaneó (QR)
//  - el invitado que se registró en la sesión de esa mesa

const CLAVE_INVITADO = 'invitado';
const CLAVE_MESA = 'mesa';

function leer(clave) {
  if (typeof localStorage === 'undefined') return null;
  try {
    return JSON.parse(localStorage.getItem(clave) ?? 'null');
  } catch {
    return null;
  }
}

export function leerInvitado() {
  const d = leer(CLAVE_INVITADO);
  return d?.id && d?.nombre && d?.sessionId ? d : null;
}

export function guardarInvitado({ id, nombre, sessionId }) {
  if (typeof localStorage === 'undefined') return;
  try {
    localStorage.setItem(CLAVE_INVITADO, JSON.stringify({ id, nombre, sessionId }));
  } catch {
    // Modo privado o almacenamiento lleno
  }
}

// Con sessionId, solo olvida si el invitado guardado pertenece a esa sesión.
// Así una pestaña vieja (de una cuenta ya cerrada) no borra la identidad que otra
// pestaña acaba de registrar en la sesión nueva, porque localStorage se comparte.
export function olvidarInvitado(sessionId) {
  if (typeof localStorage === 'undefined') return;
  if (sessionId) {
    const actual = leer(CLAVE_INVITADO);
    if (actual && actual.sessionId !== sessionId) return;
  }
  try {
    localStorage.removeItem(CLAVE_INVITADO);
  } catch {
    // Ignorar errores de almacenamiento
  }
}

// La mesa NO se olvida al cerrar la cuenta: sirve para volver a empezar en la misma mesa.
export function leerMesa() {
  const d = leer(CLAVE_MESA);
  return d?.id ? d : null;
}

export function guardarMesa({ id, restaurantId }) {
  if (typeof localStorage === 'undefined') return;
  try {
    localStorage.setItem(CLAVE_MESA, JSON.stringify({ id, restaurantId }));
  } catch {
    // Modo privado o almacenamiento lleno
  }
}

// Dirección de la pantalla de inicio de la mesa actual
export function urlInicio({ cerrada = false } = {}) {
  const params = new URLSearchParams();
  const mesa = leerMesa();
  if (mesa?.id) params.set('mesa', mesa.id);
  if (cerrada) params.set('cerrada', '1');
  const texto = params.toString();
  return texto ? `/?${texto}` : '/';
}