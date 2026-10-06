<script>
  import PlatoFila from './PlatoFila.svelte';
  import Hoja from './Hoja.svelte';
  import { formatPrecio } from '$lib/carta';

  // grupos: [{ id, nombre, platos }]  (salida de cargarCarta)
  // accion(plato): contenido opcional a la derecha de cada fila (p. ej. botón "+")
  // detalleAccion(plato): contenido opcional dentro del panel de detalle (p. ej. "Pedir")
  let { grupos, accion, detalleAccion } = $props();

  let busqueda = $state('');
  let elegida = $state('');
  let seleccionado = $state(null);

  let activa = $derived(elegida || grupos[0]?.id || '');
  let termino = $derived(busqueda.trim().toLowerCase());

  let visibles = $derived(
    termino
      ? grupos
          .map((g) => ({
            ...g,
            platos: g.platos.filter(
              (p) =>
                p.name.toLowerCase().includes(termino) ||
                p.description?.toLowerCase().includes(termino)
            )
          }))
          .filter((g) => g.platos.length)
      : grupos
  );

  // Marca el chip de la sección que se está viendo mientras haces scroll
  $effect(() => {
    if (termino) return;
    void visibles; // vuelve a observar si cambian las secciones

    const secciones = document.querySelectorAll('[data-seccion]');
    const observer = new IntersectionObserver(
      (entradas) => {
        for (const entrada of entradas) {
          if (entrada.isIntersecting) elegida = entrada.target.dataset.seccion;
        }
      },
      { rootMargin: '-150px 0px -65% 0px' }
    );

    secciones.forEach((s) => observer.observe(s));
    return () => observer.disconnect();
  });

  // Mantiene el chip activo visible dentro de la barra, sin mover la página
  $effect(() => {
    const chip = document.getElementById(`chip-${activa}`);
    const barra = chip?.parentElement;
    if (!chip || !barra) return;
    barra.scrollTo({ left: chip.offsetLeft - barra.clientWidth / 2 + chip.clientWidth / 2 });
  });

  function irA(id) {
    elegida = id;
    const reducir = window.matchMedia('(prefers-reduced-motion: reduce)').matches;
    document
      .getElementById(`seccion-${id}`)
      ?.scrollIntoView({ behavior: reducir ? 'auto' : 'smooth' });
  }
</script>

<div class="lista">
  <div class="barra">
    <input
      type="search"
      class="buscar"
      placeholder="Buscar un plato"
      aria-label="Buscar un plato"
      bind:value={busqueda}
    />

    {#if !termino && grupos.length > 1}
      <nav class="chips" aria-label="Categorías">
        {#each grupos as g}
          <button
            id="chip-{g.id}"
            class="chip"
            class:activo={activa === g.id}
            aria-current={activa === g.id ? 'true' : undefined}
            onclick={() => irA(g.id)}
          >
            {g.nombre}
          </button>
        {/each}
      </nav>
    {/if}
  </div>

  <div class="contenido">
    {#if grupos.length === 0}
      <div class="vacio">
        <span>🍽️</span>
        <h2>La carta está vacía</h2>
        <p>Todavía no hay platos cargados. Vuelve en un rato.</p>
      </div>
    {:else if visibles.length === 0}
      <div class="vacio">
        <span>🔍</span>
        <h2>Sin resultados</h2>
        <p>No encontramos platos con “{busqueda.trim()}”. Prueba con otra palabra.</p>
      </div>
    {:else}
      {#each visibles as g (g.id)}
        <section id="seccion-{g.id}" data-seccion={g.id}>
          <h2>{g.nombre}</h2>
          {#each g.platos as plato (plato.id)}
            <PlatoFila {plato} onselect={(p) => (seleccionado = p)}>
              {@render accion?.(plato)}
            </PlatoFila>
          {/each}
        </section>
      {/each}
    {/if}
  </div>
</div>

{#if seleccionado}
  <Hoja titulo={seleccionado.name} onclose={() => (seleccionado = null)}>
    {#if seleccionado.image_url}
      <img class="foto" src={seleccionado.image_url} alt={seleccionado.name} />
    {/if}

    <div class="cuerpo">
      <div class="titulo">
        <h2>{seleccionado.name}</h2>
        <span class="precio">{formatPrecio(seleccionado.price)}</span>
      </div>

      {#if seleccionado.description}
        <p class="desc">{seleccionado.description}</p>
      {/if}

      {#if seleccionado.is_available === false}
        <p class="estado">Este plato está agotado por ahora.</p>
      {/if}

      {@render detalleAccion?.(seleccionado)}

      <button class="cerrar" onclick={() => (seleccionado = null)}>Cerrar</button>
    </div>
  </Hoja>
{/if}

<style>
  .barra {
    position: sticky;
    top: 0;
    z-index: 5;
    padding: 0.9rem 1.25rem 0.75rem;
    display: flex;
    flex-direction: column;
    gap: 0.8rem;
    background: rgba(14, 14, 14, 0.8);
    backdrop-filter: blur(18px);
    -webkit-backdrop-filter: blur(18px);
    border-bottom: 1px solid rgba(255, 255, 255, 0.08);
  }

  .buscar {
    width: 100%;
    box-sizing: border-box;
    padding: 0.8rem 1rem;
    border-radius: 12px;
    border: 1px solid rgba(255, 255, 255, 0.15);
    background: rgba(255, 255, 255, 0.07);
    color: white;
    font: inherit;
    font-size: 0.9rem;
    outline: none;
  }

  .buscar::placeholder {
    color: rgba(255, 255, 255, 0.4);
  }

  .buscar:focus {
    border-color: #e8701a;
  }

  .chips {
    position: relative;
    display: flex;
    gap: 0.5rem;
    overflow-x: auto;
    margin: 0 -1.25rem;
    padding: 0 1.25rem 0.25rem;
    scrollbar-width: none;
  }

  .chips::-webkit-scrollbar {
    display: none;
  }

  .chip {
    flex-shrink: 0;
    padding: 0.5rem 1rem;
    border-radius: 999px;
    border: 1px solid rgba(255, 255, 255, 0.15);
    background: rgba(255, 255, 255, 0.06);
    color: rgba(255, 255, 255, 0.8);
    font: inherit;
    font-size: 0.85rem;
    cursor: pointer;
    transition: background 0.2s, color 0.2s;
  }

  .chip.activo {
    background: white;
    color: #111;
    border-color: white;
    font-weight: 600;
  }

  .chip:focus-visible {
    outline: 2px solid rgba(255, 255, 255, 0.6);
    outline-offset: 2px;
  }

  .contenido {
    padding: 0.5rem 1.25rem 2rem;
  }

  section {
    scroll-margin-top: 140px; /* espacio para la barra fija al saltar a una sección */
  }

  section h2 {
    margin: 1.5rem 0 0.25rem;
    font-size: 1.15rem;
    font-weight: 700;
    color: white;
  }

  .vacio {
    margin: 3rem 0;
    text-align: center;
    color: rgba(255, 255, 255, 0.55);
  }

  .vacio span {
    font-size: 2.5rem;
  }

  .vacio h2 {
    margin: 0.5rem 0 0.25rem;
    font-size: 1.1rem;
    color: white;
  }

  .vacio p {
    margin: 0;
    font-size: 0.85rem;
  }

  /* Contenido del panel de detalle */
  .foto {
    display: block;
    width: calc(100% - 2.5rem);
    margin: 0 auto;
    aspect-ratio: 16 / 10;
    object-fit: cover;
    border-radius: 18px;
  }

  .cuerpo {
    padding: 1.25rem 1.25rem 2rem;
    display: flex;
    flex-direction: column;
    gap: 0.9rem;
  }

  .titulo {
    display: flex;
    justify-content: space-between;
    align-items: flex-start;
    gap: 1rem;
  }

  .titulo h2 {
    margin: 0;
    font-size: 1.3rem;
    font-weight: 700;
    color: white;
  }

  .precio {
    font-size: 1.2rem;
    font-weight: 700;
    color: #ff8a3d;
  }

  .desc {
    margin: 0;
    font-size: 0.9rem;
    line-height: 1.55;
    color: rgba(255, 255, 255, 0.7);
  }

  .estado {
    margin: 0;
    font-size: 0.85rem;
    color: #ffd2c2;
  }

  .cerrar {
    padding: 1rem;
    border: 1px solid rgba(255, 255, 255, 0.2);
    border-radius: 12px;
    background: transparent;
    color: white;
    font: inherit;
    font-weight: 600;
    cursor: pointer;
  }

  @media (prefers-reduced-motion: reduce) {
    .chip {
      transition: none;
    }
  }
</style>