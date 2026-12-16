-- =============================================================================
-- datos_preguntas_pkg: las preguntas del rosco, en dos bancos de 25.
--   PREGUNTAS    (preguntas.csv)   : 1 jugador y jugador 1 del 1 contra 1
--   PREGUNTAS_J2 (preguntas_j2.csv): jugador 2 del 1 contra 1
-- FICHERO GENERADO por herramientas/generar_preguntas.py a partir de los
-- dos CSV. Para cambiar preguntas, edita el CSV y vuelve a ejecutar el
-- script (o edita este fichero a mano respetando las reglas de abajo).
--   * Enunciado: <= 64 caracteres, sin tildes (la fuente solo tiene ASCII + la enie).
--   * Solucion : <= 16 caracteres, MAYUSCULAS, sin tildes ni espacios.
--   * '~' representa la enie en ambos.
--   * audio_ini / audio_len: provisionales (tono de prueba de 4000 muestras).
-- =============================================================================
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.pasapalabra_pkg.all;

package datos_preguntas_pkg is
  type t_pregunta is record
    enunciado : string(1 to LONG_ENUN);
    solucion  : string(1 to LONG_RESP);
    audio_ini : natural;   -- direccion de la primera muestra en rom_audio
    audio_len : natural;   -- numero de muestras
  end record;
  type t_preguntas is array (0 to N_LETRAS-1) of t_pregunta;

  -- Rellena una cadena con espacios (enunciado) o con NUL (solucion) hasta n.
  function pad(s : string; n : natural; relleno : character) return string;

  constant PREGUNTAS    : t_preguntas;   -- banco 1
  constant PREGUNTAS_J2 : t_preguntas;   -- banco 2
  type t_bancos is array (0 to 1) of t_preguntas;
  constant BANCOS : t_bancos;            -- BANCOS(0) = PREGUNTAS, BANCOS(1) = PREGUNTAS_J2
end package;

package body datos_preguntas_pkg is
  function pad(s : string; n : natural; relleno : character) return string is
    variable r : string(1 to n) := (others => relleno);
  begin
    assert s'length <= n report "pad: texto demasiado largo: " & s severity failure;
    r(1 to s'length) := s;
    return r;
  end function;

  function P(enun, sol : string) return t_pregunta is
  begin
    return (enunciado => pad(enun, LONG_ENUN, ' '),
            solucion  => pad(sol, LONG_RESP, NUL),
            audio_ini => 0, audio_len => 4000);
  end function;

  constant PREGUNTAS : t_preguntas := (
    P("Empieza por A: Insecto que fabrica miel y cera",                "ABEJA"),
    P("Empieza por B: Mamifero marino mas grande del planeta",         "BALLENA"),
    P("Empieza por C: Hortaliza que hace llorar al cortarla",          "CEBOLLA"),
    P("Empieza por D: Cubo con puntos del 1 al 6 para jugar",          "DADO"),
    P("Empieza por E: Superficie que refleja la imagen",               "ESPEJO"),
    P("Empieza por F: Poste con luz que ilumina la calle",             "FAROLA"),
    P("Empieza por G: Instrumento musical de seis cuerdas",            "GUITARRA"),
    P("Empieza por H: Agua en estado solido",                          "HIELO"),
    P("Empieza por I: Porcion de tierra rodeada de agua",              "ISLA"),
    P("Empieza por J: Animal africano de cuello muy largo",            "JIRAFA"),
    P("Empieza por L: Conjunto de hojas impresas y encuadernadas",     "LIBRO"),
    P("Empieza por M: Fruta que cayo sobre la cabeza de Newton",       "MANZANA"),
    P("Empieza por N: Masa de vapor de agua suspendida en el cielo",   "NUBE"),
    P("Empieza por ~: Mamifero africano parecido al antilope",         "~U"),
    P("Empieza por O: Mamifero que hiberna durante el invierno",       "OSO"),
    P("Empieza por P: Construccion para cruzar un rio",                "PUENTE"),
    P("Empieza por Q: Alimento que se obtiene cuajando la leche",      "QUESO"),
    P("Empieza por R: Aparato que mide el tiempo",                     "RELOJ"),
    P("Empieza por S: Aparato de luces que regula el trafico",         "SEMAFORO"),
    P("Empieza por T: Herramienta de dos hojas para cortar",           "TIJERAS"),
    P("Empieza por U: Fruto de la vid",                                "UVA"),
    P("Empieza por V: Monte que expulsa lava y ceniza",                "VOLCAN"),
    P("Empieza por X: Instrumento de laminas que se toca con mazas",   "XILOFONO"),
    P("Empieza por Y: Producto lacteo fermentado",                     "YOGUR"),
    P("Empieza por Z: Calzado que cubre el pie",                       "ZAPATO"));

  constant PREGUNTAS_J2 : t_preguntas := (
    P("Empieza por A: Aparato volador con alas y motores",             "AVION"),
    P("Empieza por B: Vehiculo de dos ruedas que se mueve con pedales", "BICICLETA"),
    P("Empieza por C: Reptil que cambia de color",                     "CAMALEON"),
    P("Empieza por D: Mamifero marino muy listo que salta del agua",   "DELFIN"),
    P("Empieza por E: Mamifero con trompa y grandes orejas",           "ELEFANTE"),
    P("Empieza por F: Fruta roja peque~a con semillas por fuera",      "FRESA"),
    P("Empieza por G: Animal domestico que maulla",                    "GATO"),
    P("Empieza por H: Insecto que vive en colonias bajo tierra",       "HORMIGA"),
    P("Empieza por I: Casa de hielo de los esquimales",                "IGLU"),
    P("Empieza por J: Producto que hace espuma para lavarse las manos", "JABON"),
    P("Empieza por L: Felino al que llaman el rey de la selva",        "LEON"),
    P("Empieza por M: Insecto con alas de colores",                    "MARIPOSA"),
    P("Empieza por N: Fruta citrica de color anaranjado",              "NARANJA"),
    P("Empieza por ~: Ave grande de Sudamerica que no vuela",          "~ANDU"),
    P("Empieza por O: Animal del que se obtiene la lana",              "OVEJA"),
    P("Empieza por P: Molusco marino con ocho tentaculos",             "PULPO"),
    P("Empieza por Q: Numero que va despues del catorce",              "QUINCE"),
    P("Empieza por R: Roedor peque~o de cola larga",                   "RATON"),
    P("Empieza por S: Prenda que protege la cabeza del sol",           "SOMBRERO"),
    P("Empieza por T: Reptil lento con caparazon",                     "TORTUGA"),
    P("Empieza por U: Caballo de leyenda con un cuerno en la frente",  "UNICORNIO"),
    P("Empieza por V: Recipiente de cristal para beber",               "VASO"),
    P("Contiene la X: Instrumento de viento de metal",                 "SAXOFON"),
    P("Empieza por Y: Parte amarilla del huevo",                       "YEMA"),
    P("Empieza por Z: Hortaliza naranja que comen los conejos",        "ZANAHORIA"));

  constant BANCOS : t_bancos := (PREGUNTAS, PREGUNTAS_J2);
end package body;
