# Rosa Orbit

Seguimiento de satélites en español para iPhone con iOS 17 o posterior. La app calcula las posiciones en el teléfono. Funciona con órbitas públicas que tengan elementos GP válidos.

## Uso

1. Toca el nombre del satélite y busca por nombre o NORAD. Para objetos ausentes del catálogo activo, escribe el número completo y pulsa **Consultar NORAD**.
2. Elige **Usar GPS** o configura una estación manual. La ubicación GPS es una lectura puntual. Actualízala si te desplazas.
3. Abre **Órbita** para consultar el azimut desde el norte geográfico, elevación, distancia oblicua, altitud y velocidad radial. En el mapa, la línea indica la trayectoria terrestre durante una órbita.
4. En **Pases** se muestran ventanas geométricas durante las próximas 24 horas. La búsqueda usa intervalos de 20 segundos y refina los cruces por bisección. Puede omitir pases rasantes muy breves. El pase en curso muestra solo el tramo restante.
5. Para apuntar, coloca el teléfono en vertical en la ubicación elegida y orienta la cámara trasera. En **Giro** sigue la flecha. En **AR** la flecha verde menta indica cómo girar y la mira identifica la posición proyectada. La flecha naranja indica que el satélite está bajo el horizonte. Mientras se calibra la cámara, la app usa la orientación del giroscopio y la brújula cuando está disponible. Si no hay orientación válida, espera a que se recupere la lectura. El indicador corresponde a una posición calculada, no a una identificación óptica. Fondos oscuros, fundas magnéticas y estructuras metálicas pueden degradar la alineación.
6. En **Radio** consulta RX y TX en MHz. Al acercarse un satélite, la corrección sube la frecuencia de recepción y baja la de transmisión. Los valores son orientativos. La app no controla transmisores. Comprueba el estado del enlace, el modo, la región y las reglas de la misión.
7. En **3D** gira y amplía el modelo disponible. Los modelos no representan la actitud real de la nave.

## Datos y privacidad

Incluye una selección de órbitas y enlaces para el primer arranque. Al abrirse, consulta CelesTrak y SatNOGS DB y conserva copias locales. La vigencia de caché es de seis y veinticuatro horas respectivamente. Una consulta directa envía el NORAD a CelesTrak. Las coordenadas de observación no se incluyen en las consultas de datos orbitales ni de radio. El mapa utiliza Apple Maps. ARKit procesa la vista de la cámara sin grabar imágenes.

Si el catálogo está desactualizado, actualiza antes de apuntar. Las maniobras orbitales, la antigüedad de los elementos, el reloj del dispositivo y el entorno de la antena afectan las predicciones. Hay objetos sin datos públicos y transmisores sin frecuencia publicada.

## Compilación

Desde la raíz del proyecto, con Xcode 26 y XcodeGen 2.49.1 instalados, ejecuta los siguientes comandos.

```bash
xcrun swift Tools/Icon.swift
xcodegen generate
open RosaOrbit.xcodeproj
```

Para instalar en un equipo propio, selecciona el equipo de desarrollo y un identificador disponible en Xcode. La compilación de verificación en GitHub Actions produce un archivo sin firmar y una captura del simulador.

## Pruebas

```bash
swiftc App/Domain.swift Tests/Check.swift -o /tmp/OrbitCheck
/tmp/OrbitCheck Resources/seed.json Resources/links.json
node Tests/verify.cjs
```

El conjunto de referencia usa seis estados TEME obtenidos con Python sgp4 (WGS72), 40 minutos después de las épocas de los elementos incluidos. El simulador comprueba el arranque. Para probar los sensores hace falta un dispositivo físico.

## Fuentes y créditos

Seguimiento para iPhone. Motor SGP4 integrado con satellite.js 6.0.1 (MIT, licencia en Resources/SatelliteLicense.txt). Elementos GP de [CelesTrak](https://celestrak.org/). Frecuencias de [SatNOGS DB](https://db.satnogs.org/about/) y sus colaboradores, selección y reducción de campos bajo [CC BY-SA 4.0](https://creativecommons.org/licenses/by-sa/4.0/).

Geometría simplificada, sin texturas, a partir de NASA Science 3D Resources. Los modelos son ilustrativos. La orientación del vehículo en órbita no está medida.

- [ISS B](https://science.nasa.gov/3d-resources/international-space-station-iss-b/) · NASA / Michael D. Carbajal
- [Hubble B](https://science.nasa.gov/3d-resources/hubble-space-telescope-b/) · NASA Science
- [Aqua C](https://science.nasa.gov/3d-resources/aqua-c/) y [Landsat 8](https://science.nasa.gov/3d-resources/landsat-8/) · NASA / Christopher R. Meaney
- [Terra](https://science.nasa.gov/3d-resources/terra/) · NASA / Christian A. Lopez

