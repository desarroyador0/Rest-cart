<script>
  import { onMount } from 'svelte';
  import { goto } from '$app/navigation';
  import { supabase } from '$lib/supabase';
  import { cargarCarta, formatPrecio } from '$lib/carta';
  import {
    aCentavos,
    formatCentavos,
    repartirItem,
    totalesPorInvitado,
    totalMesaCentavos,
    agruparIguales
  } from '$lib/reparto';
  import { pedirPlato, agregarPersona, quitarPersona, quitarPlato } from '$lib/cuenta';
  import { leerInvitado, olvidarInvitado, leerMesa, urlInicio } from '$lib/invitado';
  import CartaLista from '$lib/components/CartaLista.svelte';
  import Hoja from '$lib/components/Hoja.svelte';

  let guestId = $state('');
  let guestName = $state('');
  let sessionId = $state('');

  let grupos = $state([]);
  let items = $state([]);
  let invitados = $state([]);

  let cargando = $state(true);
  let error = $state('');
  let vista = $state('menu'); // 'menu' | 'cuenta'
  let pidiendo = $state('');
  let recientes = $state(new Set()); // platos nuevos que todavía no se resaltaron
  let vistos = null; // ids ya conocidos (null = aún no cargó la primera vez)
  let compartiendo = $state(''); // id del plato al que se agregan personas
  let aviso = $state(null); // { texto, malo }

  let activo = true;
  let temporizadorRecarga;
  let temporizadorAviso;

  onMount(() => {
    const invitado = leerInvitado();

    // Sin invitado registrado no hay cuenta: vuelve al inicio
    if (!invitado) {
      goto(urlInicio());
      return;
    }
    // Cada invitado pertenece a una sola mesa, así que su sesión es la que manda
    sessionId = invitado.sessionId;
    guestId = invitado.id;
    guestName = invitado.nombre;

    iniciar();

    // Cualquier cambio en platos o participantes actualiza la cuenta de todos
    let channel = null;
    try {
      channel = supabase
        .channel(`cuenta-${sessionId}`)
        .on('postgres_changes', { event: '*', schema: 'public', table: 'session_items' }, programarRecarga)
        .on('postgres_changes', { event: '*', schema: 'public', table: 'item_splits' }, programarRecarga)
        .on('postgres_changes', { event: '*', schema: 'public', table: 'table_guests' }, programarRecarga)
        .on('postgres_changes', { event: 'UPDATE', schema: 'public', table: 'table_sessions' }, (cambio) => {
          if (cambio.new?.id === sessionId) verificarSesion(); // ignora cambios de otras mesas
        })
        .subscribe();
    } catch (e) {
      console.error('Error al suscribirse a la cuenta:', e?.message ?? e);
    }

    return () => {
      activo = false;
      clearTimeout(temporizadorRecarga);
      clearTimeout(temporizadorAviso);
      if (channel) supabase.removeChannel(channel);
    };
  });

  async function iniciar() {
    try {
      [grupos] = await Promise.all([cargarCarta(leerMesa()?.restaurantId), cargarCuenta()]);

      // Si el invitado ya no existe en la mesa (p. ej. se limpió la base), vuelve a registrarse
      if (!invitados.some((g) => g.id === guestId)) {
        olvidarInvitado(sessionId);
        goto(urlInicio());
        return;
      }
    } catch (e) {
      console.error('Error al iniciar la cuenta:', e?.message ?? e);
      error = 'No pudimos cargar la cuenta. Revisa tu conexión e intenta de nuevo.';
    } finally {
      cargando = false;
    }
  }

  async function cargarCuenta() {
    const [resItems, resInvitados] = await Promise.all([
      supabase
        .from('session_items')
        .select('id, dish_id, quantity, unit_price, added_by, created_at, dishes(name), item_splits(id, guest_id)')
        .eq('session_id', sessionId)
        .order('created_at', { ascending: false }), // lo más nuevo primero
      supabase
        .from('table_guests')
        .select('id, guest_name')
        .eq('session_id', sessionId)
        .order('joined_at')
    ]);

    if (resItems.error) throw resItems.error;
    if (resInvitados.error) throw resInvitados.error;
    items = resItems.data ?? [];
    invitados = resInvitados.data ?? [];
    registrarNuevos();
  }

  // Marca como "recientes" los platos que no estaban en la carga anterior (la primera carga no resalta nada)
  function registrarNuevos() {
    const ids = new Set(items.map((i) => i.id));
    if (vistos) {
      const nuevos = [...ids].filter((id) => !vistos.has(id));
      if (nuevos.length) recientes = new Set([...recientes, ...nuevos]);
    }
    vistos = ids;
  }

  // El resalte dura 2,5 s desde que miras "Mi cuenta" (si pediste desde el menú, espera a que la abras)
  $effect(() => {
    if (vista !== 'cuenta' || recientes.size === 0) return;
    const t = setTimeout(() => (recientes = new Set()), 2500);
    return () => clearTimeout(t);
  });

  // Si otra persona cerró la cuenta, esta pantalla ya no sirve: volvemos al inicio
  async function verificarSesion() {
    const { data } = await supabase
      .from('table_sessions')
      .select('is_active')
      .eq('id', sessionId)
      .maybeSingle();

    if (activo && data && data.is_active === false) {
      console.warn('La sesión', sessionId, 'está cerrada → volviendo al inicio');
      olvidarInvitado(sessionId);
      goto(urlInicio({ cerrada: true }));
    }
  }

  async function cerrarCuenta() {
    const seguro = confirm(
      'Se cerrará la cuenta para toda la mesa y nadie podrá seguir pidiendo en ella. Úsalo solo cuando ya hayan pagado. ¿Cerrar la cuenta?'
    );
    if (!seguro) return;

    const { error } = await supabase
      .from('table_sessions')
      .update({ is_active: false, closed_at: new Date().toISOString() })
      .eq('id', sessionId);

    if (error) {
      console.error('Error al cerrar la cuenta:', error.message);
      avisar('No se pudo cerrar la cuenta. Intenta de nuevo.', true);
      return;
    }
    olvidarInvitado(sessionId);
    goto(urlInicio());
  }

  // Agrupa varios eventos seguidos (pedir un plato genera dos) en una sola recarga
  function programarRecarga() {
    clearTimeout(temporizadorRecarga);
    temporizadorRecarga = setTimeout(() => cargarCuenta().catch(console.error), 200);
  }

  function avisar(texto, malo = false) {
    aviso = { texto, malo };
    clearTimeout(temporizadorAviso);
    temporizadorAviso = setTimeout(() => (aviso = null), 2500);
  }

  // ---- Datos derivados ----
  let nombres = $derived(new Map(invitados.map((i) => [i.id, i.guest_name])));
  const nombreDe = (id) => nombres.get(id) ?? 'Alguien';

  let vistaItems = $derived(
    items.map((it) => {
      const partes = repartirItem(it);
      const ids = [...partes.keys()];
      return {
        ...it,
        nombre: it.dishes?.name ?? 'Plato retirado de la carta',
        ids,
        esDueno: it.added_by === guestId,
        participo: partes.has(guestId),
        miParte: partes.get(guestId) ?? 0,
        total: aCentavos(it.unit_price) * Number(it.quantity ?? 1)
      };
    })
  );

  let misPlatos = $derived(vistaItems.filter((i) => i.participo || i.esDueno));
  let restoMesa = $derived(vistaItems.filter((i) => !i.participo && !i.esDueno));
  // Platos propios sin compartir (y los de otros sin compartir) se agrupan: "2× Flan"
  const aFila = (f) => ({
    ...f,
    base: f.items[0],
    n: f.items.length,
    miParte: f.items.reduce((a, i) => a + i.miParte, 0),
    total: f.items.reduce((a, i) => a + i.total, 0),
    nuevo: f.items.some((i) => recientes.has(i.id))
  });
  let filasMias = $derived(
    agruparIguales(misPlatos, (i) => i.esDueno && i.ids.length === 1).map(aFila)
  );
  let filasResto = $derived(agruparIguales(restoMesa, (i) => i.ids.length === 1).map(aFila));

  let totales = $derived(totalesPorInvitado(items));
  let miTotal = $derived(totales.get(guestId) ?? 0);
  let totalMesa = $derived(totalMesaCentavos(items));

  let resumen = $derived(
    [...totales.entries()]
      .map(([id, centavos]) => ({ id, nombre: nombreDe(id), centavos }))
      .sort((a, b) => b.centavos - a.centavos)
  );

  let platoCompartiendo = $derived(vistaItems.find((i) => i.id === compartiendo));
  let candidatos = $derived(
    platoCompartiendo ? invitados.filter((g) => !platoCompartiendo.ids.includes(g.id)) : []
  );

  // ---- Acciones ----
  async function ejecutar(accion, mensajeOk, mensajeError) {
    try {
      await accion();
      await cargarCuenta();
      if (mensajeOk) avisar(mensajeOk);
    } catch (e) {
      console.error(mensajeError, e?.message ?? e);
      avisar(mensajeError, true);
    }
  }

  async function pedir(plato) {
    if (pidiendo) return;
    pidiendo = plato.id;
    await ejecutar(
      () => pedirPlato({ sessionId, plato, guestId }),
      `${plato.name} agregado a tu cuenta`,
      'No se pudo agregar el plato. Intenta de nuevo.'
    );
    pidiendo = '';
  }

  const agregar = (itemId, id) =>
    ejecutar(() => agregarPersona(itemId, id), `${nombreDe(id)} agregado al plato`, 'No se pudo agregar a la persona.');

  const sacar = (itemId, id) =>
    ejecutar(() => quitarPersona(itemId, id), `${nombreDe(id)} fue quitado del plato`, 'No se pudo quitar a la persona.');

  const salirme = (it) =>
    ejecutar(() => quitarPersona(it.id, guestId), `Saliste de ${it.nombre}`, 'No se pudo salir del plato.');

  function eliminar(it) {
    if (it.ids.length > 1 && !confirm(`${it.nombre} está compartido. Se quitará de la cuenta de todos. ¿Continuar?`)) return;
    ejecutar(() => quitarPlato(it.id), `${it.nombre} eliminado`, 'No se pudo quitar el plato.');
  }

  // "+" en un grupo: pide otra unidad igual (mismo plato, mismo precio)
  async function otroMas(fila) {
    if (pidiendo) return;
    const it = fila.base;
    pidiendo = fila.clave;
    await ejecutar(
      () => pedirPlato({ sessionId, plato: { id: it.dish_id, price: it.unit_price }, guestId }),
      `${it.nombre}: ahora son ${fila.n + 1}`,
      'No se pudo agregar otro. Intenta de nuevo.'
    );
    pidiendo = '';
  }

  // "−" en un grupo: quita la unidad más reciente
  async function quitarUno(fila) {
    if (pidiendo) return;
    const unidad = fila.items[0];
    pidiendo = fila.clave;
    await ejecutar(
      () => quitarPlato(unidad.id),
      fila.n > 1 ? `Quitaste uno de ${unidad.nombre}` : `${unidad.nombre} eliminado`,
      'No se pudo quitar el plato.'
    );
    pidiendo = '';
  }

  function cambiarVista(v) {
    vista = v;
    window.scrollTo({ top: 0 });
  }
</script>

<main class="screen">
  <div class="glow"></div>

  <header class="cabecera">
    <a class="volver" href="/dashboard" aria-label="Volver al dashboard">←</a>
    <div>
      <h1>Cuenta compartida</h1>
      <p>Conectado como <strong>{guestName}</strong></p>
    </div>
  </header>

  {#if cargando}
    <p class="aviso-centro">Cargando la cuenta...</p>
  {:else if error}
    <p class="aviso-centro malo" role="alert">{error}</p>
  {:else}
    <!-- Menú: se oculta (no se destruye) para conservar búsqueda y posición -->
    <div hidden={vista !== 'menu'}>
      <CartaLista {grupos}>
        {#snippet accion(plato)}
          <button
            class="mas"
            aria-label="Pedir {plato.name}"
            disabled={plato.is_available === false || pidiendo === plato.id}
            onclick={() => pedir(plato)}
          >
            +
          </button>
        {/snippet}
        {#snippet detalleAccion(plato)}
          <button
            class="pedir"
            disabled={plato.is_available === false || pidiendo === plato.id}
            onclick={() => pedir(plato)}
          >
            Pedir · {formatPrecio(plato.price)}
          </button>
        {/snippet}
      </CartaLista>
    </div>

    {#if vista === 'cuenta'}
      <section class="cuenta">
        <div class="resumen">
          <div>
            <p class="etiqueta">Tú pagas</p>
            <p class="monto">{formatCentavos(miTotal)}</p>
          </div>
          <p class="mesa-total">
            Total de la mesa
            <strong>{formatCentavos(totalMesa)}</strong>
          </p>
        </div>

        <h2>Mis platos</h2>
        {#if filasMias.length === 0}
          <p class="vacio">
            Todavía no pediste nada.
            <button class="enlace" onclick={() => cambiarVista('menu')}>Ir al menú</button>
          </p>
        {:else}
          <ul class="platos">
            {#each filasMias as f (f.clave)}
              {@const it = f.base}
              <li class="plato" class:nuevo={f.nuevo}>
                <div class="linea">
                  <div class="nombre">
                    <strong>{f.n > 1 ? `${f.n}× ` : ''}{it.nombre}</strong>
                    {#if f.n > 1}
                      <small>{formatCentavos(it.total)} cada uno</small>
                    {/if}
                    {#if !it.esDueno}
                      <small>Pedido por {nombreDe(it.added_by)}</small>
                    {/if}
                    {#if it.ids.length > 1}
                      <small>Tu parte de {formatCentavos(it.total)} · {it.ids.length} personas</small>
                    {/if}
                  </div>
                  <span class="precio">{formatCentavos(f.miParte)}</span>
                </div>

                {#if it.esDueno && it.ids.length > 1}
                  <ul class="personas" aria-label="Personas en este plato">
                    {#each it.ids.filter((id) => id !== guestId) as id}
                      <li>
                        {nombreDe(id)}
                        <button aria-label="Quitar a {nombreDe(id)} de {it.nombre}" onclick={() => sacar(it.id, id)}>×</button>
                      </li>
                    {/each}
                  </ul>
                {/if}

                <div class="acciones">
                  {#if it.esDueno && it.ids.length === 1}
                    <div class="paso" role="group" aria-label="Cantidad de {it.nombre}">
                      <button
                        aria-label="Quitar uno de {it.nombre}"
                        disabled={pidiendo === f.clave}
                        onclick={() => quitarUno(f)}
                      >
                        −
                      </button>
                      <span aria-live="polite">{f.n}</span>
                      <button
                        aria-label="Agregar otro {it.nombre}"
                        disabled={!it.dish_id || pidiendo === f.clave}
                        onclick={() => otroMas(f)}
                      >
                        +
                      </button>
                    </div>
                    <button class="sec" onclick={() => (compartiendo = it.id)}>
                      {f.n > 1 ? 'Compartir uno' : 'Compartir'}
                    </button>
                  {:else if it.esDueno}
                    <button class="sec" onclick={() => (compartiendo = it.id)}>Agregar persona</button>
                    <button class="peligro" onclick={() => eliminar(it)}>Quitar plato</button>
                  {:else}
                    <button class="sec" onclick={() => salirme(it)}>Salirme del plato</button>
                  {/if}
                </div>
              </li>
            {/each}
          </ul>
        {/if}

        {#if filasResto.length > 0}
          <h2>Resto de la mesa</h2>
          <ul class="platos">
            {#each filasResto as f (f.clave)}
              {@const it = f.base}
              <li class="plato leve" class:nuevo={f.nuevo}>
                <div class="linea">
                  <div class="nombre">
                    <strong>{f.n > 1 ? `${f.n}× ` : ''}{it.nombre}</strong>
                    <small>
                      {#if it.ids.length > 1}
                        Compartido: {it.ids.map(nombreDe).join(', ')}
                      {:else}
                        Pedido por {nombreDe(it.added_by)}
                      {/if}
                    </small>
                  </div>
                  <span class="precio">{formatCentavos(f.total)}</span>
                </div>
              </li>
            {/each}
          </ul>
        {/if}

        {#if resumen.length > 0}
          <h2>Cuánto paga cada uno</h2>
          <ul class="cobro">
            {#each resumen as r (r.id)}
              <li class:yo={r.id === guestId}>
                <span>{r.nombre}{r.id === guestId ? ' (tú)' : ''}</span>
                <strong>{formatCentavos(r.centavos)}</strong>
              </li>
            {/each}
            <li class="total">
              <span>Total</span>
              <strong>{formatCentavos(totalMesa)}</strong>
            </li>
          </ul>
        {/if}

        <div class="cierre">
          <button class="peligro" onclick={cerrarCuenta}>Cerrar la cuenta de la mesa</button>
          <p>Úsalo cuando ya hayan pagado. Se cierra para todos.</p>
        </div>

        <p class="nota">
          Esta cuenta es una referencia para ordenarse en la mesa. El total oficial lo da el mozo
          y puede incluir propina u otros cargos.
        </p>
      </section>
    {/if}
  {/if}
</main>

{#if !cargando && !error}
  <nav class="nav" aria-label="Secciones">
    <button class:activo={vista === 'menu'} aria-current={vista === 'menu' ? 'page' : undefined} onclick={() => cambiarVista('menu')}>
      <span>Menú</span>
    </button>
    <button class:activo={vista === 'cuenta'} aria-current={vista === 'cuenta' ? 'page' : undefined} onclick={() => cambiarVista('cuenta')}>
      <span>Mi cuenta</span>
      <small>{formatCentavos(miTotal)}</small>
    </button>
  </nav>
{/if}

{#if platoCompartiendo}
  <Hoja titulo="Agregar persona a {platoCompartiendo.nombre}" onclose={() => (compartiendo = '')}>
    <div class="hoja-cuerpo">
      <h2>Compartir {platoCompartiendo.nombre}</h2>
      <p class="hoja-ayuda">
        El plato se divide en partes iguales entre todos los que agregues.
      </p>

      {#if candidatos.length === 0}
        <p class="vacio">No hay más personas en la mesa para agregar.</p>
      {:else}
        <ul class="candidatos">
          {#each candidatos as g (g.id)}
            <li>
              <span>{g.guest_name}{g.id === guestId ? ' (tú)' : ''}</span>
              <button class="sec" onclick={() => agregar(platoCompartiendo.id, g.id)}>Agregar</button>
            </li>
          {/each}
        </ul>
      {/if}

      <button class="listo" onclick={() => (compartiendo = '')}>Listo</button>
    </div>
  </Hoja>
{/if}

<div class="toast" role="status" aria-live="polite">
  {#if aviso}
    <p class:malo={aviso.malo}>{aviso.texto}</p>
  {/if}
</div>

<style>
  .screen {
    position: relative;
    min-height: 100dvh;
    max-width: 430px;
    margin: 0 auto;
    padding-bottom: 5.5rem; /* espacio para la barra inferior */
    overflow-x: clip;
    background: linear-gradient(180deg, #1c1c1c 0%, #0b0b0b 100%);
  }

  .glow {
    position: absolute;
    top: 0;
    left: 50%;
    width: 130%;
    height: 260px;
    transform: translateX(-50%);
    background: radial-gradient(
      ellipse at center,
      rgba(232, 112, 26, 0.4) 0%,
      rgba(232, 112, 26, 0.1) 45%,
      transparent 70%
    );
    filter: blur(30px);
    pointer-events: none;
  }

  .cabecera {
    position: relative;
    display: flex;
    align-items: center;
    gap: 0.9rem;
    padding: 1.25rem 1.25rem 0.5rem;
  }

  .cabecera h1 {
    margin: 0;
    font-size: 1.4rem;
    font-weight: 700;
    color: rgba(255, 255, 255, 0.95);
  }

  .cabecera p {
    margin: 0.1rem 0 0;
    font-size: 0.78rem;
    color: rgba(255, 255, 255, 0.55);
  }

  .cabecera strong {
    color: white;
    font-weight: 600;
  }

  .volver {
    width: 40px;
    height: 40px;
    flex-shrink: 0;
    display: grid;
    place-items: center;
    border-radius: 50%;
    color: white;
    text-decoration: none;
    font-size: 1.2rem;
    background: rgba(255, 255, 255, 0.1);
  }

  .volver:hover,
  .volver:focus-visible {
    background: rgba(255, 255, 255, 0.2);
    outline: none;
  }

  .aviso-centro {
    margin: 3rem 1.25rem;
    text-align: center;
    font-size: 0.9rem;
    color: rgba(255, 255, 255, 0.5);
  }

  .malo {
    color: #ffd2c2;
  }

  /* Botones del menú */
  .mas {
    flex-shrink: 0;
    width: 40px;
    height: 40px;
    border: none;
    border-radius: 50%;
    background: white;
    color: #111;
    font: inherit;
    font-size: 1.4rem;
    line-height: 1;
    cursor: pointer;
  }

  .mas:disabled,
  .pedir:disabled {
    opacity: 0.4;
    cursor: not-allowed;
  }

  .pedir {
    padding: 1rem;
    border: none;
    border-radius: 12px;
    background: white;
    color: #111;
    font: inherit;
    font-weight: 600;
    cursor: pointer;
  }

  /* Vista de cuenta */
  .cuenta {
    position: relative;
    padding: 0.5rem 1.25rem 1rem;
  }

  /* Resumen fijo arriba: tu monto siempre a la vista mientras recorres la cuenta */
  .resumen {
    position: sticky;
    top: 0;
    z-index: 4;
    display: flex;
    justify-content: space-between;
    align-items: flex-end;
    gap: 1rem;
    margin: 0 -1.25rem;
    padding: 0.8rem 1.25rem;
    background: rgba(20, 20, 20, 0.92);
    backdrop-filter: blur(16px);
    -webkit-backdrop-filter: blur(16px);
    border-bottom: 1px solid rgba(255, 255, 255, 0.1);
  }

  .resumen p {
    margin: 0;
  }

  .etiqueta {
    font-size: 0.75rem;
    color: rgba(255, 255, 255, 0.6);
  }

  .monto {
    font-size: 1.9rem;
    font-weight: 700;
    line-height: 1.1;
    color: #ff8a3d;
  }

  .mesa-total {
    text-align: right;
    font-size: 0.72rem;
    line-height: 1.35;
    color: rgba(255, 255, 255, 0.55);
  }

  .mesa-total strong {
    display: block;
    font-size: 0.95rem;
    color: white;
  }

  .cuenta h2 {
    margin: 1.6rem 0 0.4rem;
    font-size: 1.05rem;
    font-weight: 700;
    color: white;
  }

  .vacio {
    margin: 1rem 0;
    font-size: 0.88rem;
    color: rgba(255, 255, 255, 0.55);
  }

  .enlace {
    padding: 0;
    border: none;
    background: none;
    color: white;
    font: inherit;
    text-decoration: underline;
    cursor: pointer;
  }

  ul {
    margin: 0;
    padding: 0;
    list-style: none;
  }

  .platos {
    display: flex;
    flex-direction: column;
    gap: 0.6rem;
  }

  .plato {
    padding: 0.9rem 1rem;
    border-radius: 14px;
    border: 1px solid rgba(255, 255, 255, 0.1);
    background: rgba(255, 255, 255, 0.06);
  }

  .plato.leve {
    background: transparent;
  }

  .linea {
    display: flex;
    justify-content: space-between;
    align-items: flex-start;
    gap: 1rem;
  }

  .nombre {
    display: flex;
    flex-direction: column;
    gap: 0.15rem;
    min-width: 0;
  }

  .nombre strong {
    font-size: 0.95rem;
    font-weight: 600;
    color: white;
  }

  .nombre small {
    font-size: 0.76rem;
    color: rgba(255, 255, 255, 0.55);
  }

  .precio {
    flex-shrink: 0;
    font-weight: 700;
    font-size: 0.95rem;
    color: #ff8a3d;
  }

  .personas {
    display: flex;
    flex-wrap: wrap;
    gap: 0.4rem;
    margin-top: 0.7rem;
  }

  .personas li {
    display: inline-flex;
    align-items: center;
    gap: 0.35rem;
    padding: 0.25rem 0.3rem 0.25rem 0.7rem;
    border-radius: 999px;
    font-size: 0.78rem;
    background: rgba(255, 255, 255, 0.1);
    color: white;
  }

  .personas button {
    width: 22px;
    height: 22px;
    border: none;
    border-radius: 50%;
    background: rgba(255, 255, 255, 0.15);
    color: white;
    font: inherit;
    line-height: 1;
    cursor: pointer;
  }

  .acciones {
    display: flex;
    gap: 0.5rem;
    margin-top: 0.8rem;
  }

  .sec,
  .peligro {
    padding: 0.55rem 0.9rem;
    border-radius: 10px;
    font: inherit;
    font-size: 0.8rem;
    font-weight: 600;
    cursor: pointer;
  }

  .sec {
    border: 1px solid rgba(255, 255, 255, 0.25);
    background: rgba(255, 255, 255, 0.08);
    color: white;
  }

  .peligro {
    border: 1px solid rgba(220, 70, 40, 0.5);
    background: transparent;
    color: #ffb4a0;
  }

  .cobro li {
    display: flex;
    justify-content: space-between;
    padding: 0.7rem 0;
    border-bottom: 1px solid rgba(255, 255, 255, 0.08);
    font-size: 0.92rem;
    color: rgba(255, 255, 255, 0.8);
  }

  .cobro li.yo {
    color: white;
    font-weight: 600;
  }

  .cobro li.total {
    border-bottom: none;
    color: white;
    font-size: 1rem;
  }

  /* Contador "− 2 +" para platos propios sin compartir */
  .paso {
    display: inline-flex;
    align-items: center;
    border: 1px solid rgba(255, 255, 255, 0.25);
    border-radius: 10px;
    background: rgba(255, 255, 255, 0.08);
  }

  .paso button {
    width: 38px;
    height: 36px;
    border: none;
    background: none;
    color: white;
    font: inherit;
    font-size: 1.2rem;
    line-height: 1;
    cursor: pointer;
  }

  .paso button:disabled {
    opacity: 0.4;
    cursor: not-allowed;
  }

  .paso button:focus-visible {
    outline: 2px solid rgba(255, 255, 255, 0.6);
    border-radius: 10px;
  }

  .paso span {
    min-width: 1.5rem;
    text-align: center;
    font-weight: 700;
    font-size: 0.95rem;
    color: white;
  }

  /* Plato recién agregado: destello naranja que se apaga solo */
  .plato.nuevo {
    border-color: #ff8a3d;
    animation: resaltar 2.5s ease-out;
  }

  @keyframes resaltar {
    from {
      background: rgba(255, 138, 61, 0.35);
    }
  }

  @media (prefers-reduced-motion: reduce) {
    .plato.nuevo {
      animation: none;
      background: rgba(255, 138, 61, 0.18);
    }
  }

  .cierre {
    margin-top: 2rem;
    padding-top: 1.2rem;
    border-top: 1px solid rgba(255, 255, 255, 0.08);
    display: flex;
    flex-direction: column;
    align-items: flex-start;
    gap: 0.5rem;
  }

  .cierre p {
    margin: 0;
    font-size: 0.74rem;
    color: rgba(255, 255, 255, 0.4);
  }

  .nota {
    margin: 1.5rem 0 0;
    font-size: 0.74rem;
    line-height: 1.5;
    color: rgba(255, 255, 255, 0.4);
  }

  /* Barra inferior */
  .nav {
    position: fixed;
    z-index: 20;
    left: 50%;
    bottom: 0;
    transform: translateX(-50%);
    width: 100%;
    max-width: 430px;
    box-sizing: border-box;
    display: grid;
    grid-template-columns: 1fr 1fr;
    gap: 0.5rem;
    padding: 0.7rem 1rem calc(0.7rem + env(safe-area-inset-bottom, 0px));
    background: rgba(14, 14, 14, 0.85);
    backdrop-filter: blur(18px);
    -webkit-backdrop-filter: blur(18px);
    border-top: 1px solid rgba(255, 255, 255, 0.1);
  }

  .nav button {
    display: flex;
    flex-direction: column;
    align-items: center;
    gap: 0.1rem;
    padding: 0.6rem;
    border: 1px solid transparent;
    border-radius: 12px;
    background: transparent;
    color: rgba(255, 255, 255, 0.65);
    font: inherit;
    font-size: 0.9rem;
    cursor: pointer;
  }

  .nav button small {
    font-size: 0.75rem;
    opacity: 0.8;
  }

  .nav button.activo {
    background: white;
    color: #111;
    font-weight: 600;
  }

  .nav button:focus-visible {
    outline: 2px solid rgba(255, 255, 255, 0.6);
    outline-offset: 2px;
  }

  /* Contenido de la hoja para agregar personas */
  .hoja-cuerpo {
    padding: 0.5rem 1.25rem 2rem;
    display: flex;
    flex-direction: column;
    gap: 0.8rem;
  }

  .hoja-cuerpo h2 {
    margin: 0;
    font-size: 1.15rem;
    font-weight: 700;
    color: white;
  }

  .hoja-ayuda {
    margin: 0;
    font-size: 0.82rem;
    color: rgba(255, 255, 255, 0.55);
  }

  .candidatos li {
    display: flex;
    justify-content: space-between;
    align-items: center;
    padding: 0.7rem 0;
    border-bottom: 1px solid rgba(255, 255, 255, 0.08);
    color: white;
    font-size: 0.92rem;
  }

  .listo {
    margin-top: 0.4rem;
    padding: 1rem;
    border: none;
    border-radius: 12px;
    background: white;
    color: #111;
    font: inherit;
    font-weight: 600;
    cursor: pointer;
  }

  /* Aviso breve */
  .toast {
    position: fixed;
    z-index: 40;
    left: 50%;
    bottom: 6rem;
    transform: translateX(-50%);
    width: calc(100% - 2rem);
    max-width: 380px;
    pointer-events: none;
  }

  .toast p {
    margin: 0;
    padding: 0.75rem 1rem;
    border-radius: 12px;
    text-align: center;
    font-size: 0.85rem;
    color: white;
    background: rgba(40, 40, 40, 0.95);
    border: 1px solid rgba(255, 255, 255, 0.15);
  }

  .toast p.malo {
    color: #ffd2c2;
    background: rgba(90, 30, 20, 0.95);
    border-color: rgba(220, 70, 40, 0.5);
  }
</style>