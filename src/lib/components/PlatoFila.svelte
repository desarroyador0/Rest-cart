<script>
  import { formatPrecio } from '$lib/carta';

  // onselect: se llama con el plato al tocar la fila.
  // children (opcional): contenido extra a la derecha, p. ej. un botón "Agregar" en /compartida.
  let { plato, onselect, children } = $props();

  let fallo = $state(false);
  let disponible = $derived(plato.is_available !== false);
</script>

<div class="fila" class:agotado={!disponible}>
  <button class="info" onclick={() => onselect?.(plato)}>
    <span class="texto">
      <strong>{plato.name}</strong>
      {#if plato.description}
        <small>{plato.description}</small>
      {/if}
      <span class="pie">
        <span class="precio">{formatPrecio(plato.price)}</span>
        {#if !disponible}
          <span class="etiqueta">Agotado</span>
        {/if}
      </span>
    </span>

    {#if plato.image_url && !fallo}
      <img src={plato.image_url} alt="" loading="lazy" onerror={() => (fallo = true)} />
    {/if}
  </button>

  {@render children?.()}
</div>

<style>
  .fila {
    display: flex;
    align-items: center;
    gap: 0.5rem;
    border-bottom: 1px solid rgba(255, 255, 255, 0.08);
  }

  .info {
    flex: 1;
    min-width: 0;
    display: flex;
    align-items: center;
    justify-content: space-between;
    gap: 1rem;
    padding: 1rem 0;
    border: none;
    background: none;
    color: inherit;
    font: inherit;
    text-align: left;
    cursor: pointer;
  }

  .info:focus-visible {
    outline: 2px solid rgba(255, 255, 255, 0.5);
    outline-offset: 2px;
    border-radius: 8px;
  }

  .texto {
    display: flex;
    flex-direction: column;
    gap: 0.25rem;
    min-width: 0;
  }

  strong {
    font-size: 0.98rem;
    font-weight: 600;
    color: white;
  }

  small {
    font-size: 0.78rem;
    line-height: 1.4;
    color: rgba(255, 255, 255, 0.55);
    display: -webkit-box;
    -webkit-line-clamp: 2;
    line-clamp: 2;
    -webkit-box-orient: vertical;
    overflow: hidden;
  }

  .pie {
    display: flex;
    align-items: center;
    gap: 0.6rem;
    margin-top: 0.2rem;
  }

  .precio {
    font-weight: 700;
    font-size: 0.95rem;
    color: #ff8a3d;
  }

  .etiqueta {
    padding: 0.1rem 0.5rem;
    border-radius: 999px;
    font-size: 0.7rem;
    background: rgba(255, 255, 255, 0.12);
    color: rgba(255, 255, 255, 0.7);
  }

  img {
    flex-shrink: 0;
    width: 84px;
    height: 84px;
    border-radius: 14px;
    object-fit: cover;
  }

  .agotado .texto,
  .agotado img {
    opacity: 0.45;
  }
</style>
