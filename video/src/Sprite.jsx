export const Sprite = ({ rows, scale, color }) => (
  <svg width={rows[0].length * scale} height={rows.length * scale} shapeRendering="crispEdges">
    {rows.flatMap((row, y) =>
      [...row].map((cell, x) =>
        cell === "#" ? <rect key={`${x}-${y}`} x={x * scale} y={y * scale} width={scale} height={scale} fill={color} /> : null,
      ),
    )}
  </svg>
);
