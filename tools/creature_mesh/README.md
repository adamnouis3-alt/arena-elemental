# Cuadrúpedos: de Hunyuan 3D a revisión de escultura

Herramientas de arte offline. No importan nada en Planta 1, no sustituyen modelos del juego y rechazan entradas con esqueleto o morphs: no borran esos datos para hacerlas encajar.

1. Dejar intactos el GLB de Hunyuan, la referencia y el registro de generación. Generar primero un informe ligero:

       blender -b --python-exit-code 1 --python tools/creature_mesh/prepare_quadruped.py -- input.glb review/ciervo-audit --front=-Y --audit-only

   La opción --front describe hacia dónde mira el hocico después de importar en Blender; no es necesariamente el eje del archivo original.
2. En vista ortográfica frontal/lateral, contrastar silueta y zócalo de los cuatro pies. Medir suelo y cruz (nunca altura de asta). Si las plantas no coinciden en altura, no estirar todo el animal; corregir por pata en la revisión de escultura.
3. En revision.json, revisar candidatos por IDs estables, coordenadas y aristas abiertas. Una pezuña, ojo, asta, oreja separada o tira de pelo no es ruido por el mero hecho de estar separada. Si se confirma un fragmento ajeno, repetir en un destino nuevo con --drop "NombreDeMalla:C0012".
4. Crear el maestro y el LOD de revisión en un nuevo directorio:

       blender -b --python-exit-code 1 --python tools/creature_mesh/prepare_quadruped.py -- input.glb review/ciervo-prep --front=-Y --floor-z 0.06 --shoulder-source-z 1.22 --shoulder-height .84 --review-triangle-budget 40000 --no-high-glb

   Cotas solo de ejemplo. Escultura-alta.blend contiene la malla de alta y texturas empaquetadas; review/lod-preview.glb es un derivado de revisión, no un LOD de producción. Sin --no-high-glb, se exporta además review/alta.glb.
5. Crear otro .blend para esculpir. Corregir primero proporción/volumen en vista lateral y tres cuartos; estudiar solapas de orejas, mandíbula, carpos y corvejones, apoyos y transición a garras/cascos. Usar máscaras locales; no aplicar suavizado global a pelaje, zarcillos, astas ni uniones. Comparar desde 3/4 frontal y trasera para encontrar cavidades falsas y patas fusionadas. Distinguir arreglos de malla de cambios de textura. Conservar alta y preview por separado.
6. Comprobar suelo, escala, fuentes SHA, recuento y desviación exterior de la versión ligera. Revisar visualmente oídos, ojos, astas, colmillos y uñas a ambos lados: el informe numérico no comprueba anatomía. No asignar una criatura a la fauna hasta que escultura, retopología, UV, rig, animación y coste real de GPU se validen en otra fase.

Convención de exportación: Blender +Z arriba, −Y delante; glTF y Godot +Y arriba, +Z delante. El autoajuste no verificado aparece marcado en el informe y no equivale a una escala de juego confirmada.
