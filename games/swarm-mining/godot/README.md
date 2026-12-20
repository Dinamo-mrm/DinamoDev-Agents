# Godot prototype

## Requisitos
- Godot 4.x estable.
- Abrir este directorio como proyecto Godot.
- La escena inicial es `res://scenes/main.tscn`.

## Controles
- Flechas: desplazamiento isométrico.
- E: extraer el nodo mineral más cercano cuando esté dentro del radio.

## Estado
Este es un prototipo visual local para validar cámara isométrica, fortaleza y primer gesto de minería. Los recursos viven en memoria y se reinician al cerrar el juego. Todavía no representa una economía persistente ni ejecuta agentes reales.

## Próxima iteración
Sustituir el mapa dibujado por TileMapLayer y tiles originales; añadir navegación, colisiones, excavación por celdas, animaciones, guardado de sesión y conexión al Game API.
