BEGIN;

-- Agregar código de seguimiento a los pedidos.
ALTER TABLE pedidos
  ADD COLUMN IF NOT EXISTS codigo_seguimiento VARCHAR(40);

CREATE UNIQUE INDEX IF NOT EXISTS uq_pedidos_codigo_seguimiento
  ON pedidos(codigo_seguimiento);

-- Crear tabla de historial de cambios de estado.
CREATE TABLE IF NOT EXISTS historial_pedido (
  id_historial BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,

  id_pedido INTEGER NOT NULL
    REFERENCES pedidos(id_pedido) ON DELETE RESTRICT,

  estado_anterior VARCHAR(30) CHECK (
    estado_anterior IN (
      'En preparación',
      'Enviado',
      'Listo para retiro',
      'Entregado',
      'Cancelado'
    )
  ),

  estado_nuevo VARCHAR(30) NOT NULL CHECK (
    estado_nuevo IN (
      'En preparación',
      'Enviado',
      'Listo para retiro',
      'Entregado',
      'Cancelado'
    )
  ),

  id_usuario BIGINT
    REFERENCES usuarios(id_usuario) ON DELETE RESTRICT,

  origen VARCHAR(20) NOT NULL CHECK (
    origen IN ('creacion', 'cambio', 'migracion')
  ),

  fecha TIMESTAMPTZ NOT NULL DEFAULT clock_timestamp(),

  CHECK (
    (
      origen = 'creacion'
      AND estado_anterior IS NULL
      AND estado_nuevo = 'En preparación'
      AND id_usuario IS NOT NULL
    )
    OR (
      origen = 'cambio'
      AND estado_anterior IS NOT NULL
      AND estado_anterior <> estado_nuevo
      AND id_usuario IS NOT NULL
    )
    OR (
      origen = 'migracion'
      AND estado_anterior IS NULL
      AND id_usuario IS NULL
    )
  )
);

-- Índice para consultar el historial de cada pedido.
CREATE INDEX IF NOT EXISTS idx_historial_pedido
  ON historial_pedido(id_pedido, id_historial);

-- Asignar códigos a despachos enviados o entregados.
UPDATE pedidos
SET codigo_seguimiento = 'SV-' || id_pedido::text
WHERE entrega = 'despacho'
  AND estado IN ('Enviado', 'Entregado')
  AND codigo_seguimiento IS NULL;

-- Registrar el estado actual de los pedidos existentes.
-- La fecha corresponde a la migración, no a cambios anteriores.
INSERT INTO historial_pedido (
  id_pedido,
  estado_anterior,
  estado_nuevo,
  id_usuario,
  origen
)
SELECT
  p.id_pedido,
  NULL,
  p.estado,
  NULL,
  'migracion'
FROM pedidos p
WHERE NOT EXISTS (
  SELECT 1
  FROM historial_pedido h
  WHERE h.id_pedido = p.id_pedido
);

COMMIT;