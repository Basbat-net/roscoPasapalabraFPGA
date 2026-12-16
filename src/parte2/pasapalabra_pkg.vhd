-- =============================================================================
-- pasapalabra_pkg: tipos y constantes comunes a TODO el proyecto (P1, P2 y P3).
-- Es el "contrato": si alguien cambia algo aqui, avisa a los otros dos.
-- =============================================================================
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

package pasapalabra_pkg is
  constant N_LETRAS  : natural := 25;   -- A..Z con Ñ, sin K ni W
  constant LONG_RESP : natural := 16;   -- caracteres maximos de una respuesta
  constant LONG_ENUN : natural := 64;   -- caracteres de un enunciado en pantalla
  constant T_PARTIDA : natural := 150;  -- segundos por partida

  -- Caracter: ASCII; Ñ = x"D1"; relleno de respuestas/soluciones = x"00"
  subtype t_char is std_logic_vector(7 downto 0);
  constant CHAR_ENIE : t_char := x"D1";

  -- Estado de cada letra del rosco
  subtype t_estado is std_logic_vector(1 downto 0);
  constant PENDIENTE : t_estado := "00";
  constant ACERTADA  : t_estado := "01";
  constant FALLADA   : t_estado := "10";
  constant PASADA    : t_estado := "11";
  type t_rosco is array (0 to N_LETRAS-1) of t_estado;

  -- Texto de 16 caracteres: caracter 0 en bits 127..120
  subtype t_texto is std_logic_vector(LONG_RESP*8-1 downto 0);

  -- Fase del juego (salida de la FSM, la usa la VGA para saber que pintar)
  subtype t_fase is std_logic_vector(2 downto 0);
  constant F_INICIO  : t_fase := "000";  -- pantalla "pulsa BTNC"
  constant F_JUEGO   : t_fase := "001";  -- jugando (pregunta en pantalla)
  constant F_ACIERTO : t_fase := "010";  -- feedback verde 1 s
  constant F_FALLO   : t_fase := "011";  -- feedback rojo 2 s + solucion
  constant F_FIN     : t_fase := "100";  -- partida terminada
  constant F_TURNO   : t_fase := "101";  -- 1 contra 1: cambio de turno ("pulsa BTNC")
  constant F_REBOTE  : t_fase := "110";  -- rebote: el otro jugador contesta

  -- Modo de juego (switches SW1 SW0, se guardan al empezar la partida)
  --   SW0 = 2 jugadores, SW1 = rebote (solo cuenta con SW0 arriba)
  subtype t_modo is std_logic_vector(1 downto 0);

  -- Resultado del modo 1 contra 1 (bloque arbitro)
  subtype t_ganador is std_logic_vector(1 downto 0);
  constant EMPATE    : t_ganador := "00";
  constant GANA_J1   : t_ganador := "01";
  constant GANA_J2   : t_ganador := "10";

  -- Letra que corresponde a cada posicion del rosco (util para la VGA)
  type t_tabla_letras is array (0 to N_LETRAS-1) of t_char;
  constant LETRA_ASCII : t_tabla_letras := (
    x"41", x"42", x"43", x"44", x"45", x"46", x"47", x"48", x"49", x"4A",  -- A B C D E F G H I J
    x"4C", x"4D", x"4E", x"D1", x"4F", x"50", x"51", x"52", x"53", x"54",  -- L M N Ñ O P Q R S T
    x"55", x"56", x"58", x"59", x"5A");                                    -- U V X Y Z

  -- Convierte un caracter de un literal VHDL a t_char.
  -- Convenio: '~' en los literales representa la Ñ (evita lios de codificacion UTF-8/Latin-1).
  function a_char(c : character) return t_char;

  -- Convierte una cadena (<= 16 caracteres) a t_texto, rellenando con x"00".
  function a_texto(s : string) return t_texto;
end package;

package body pasapalabra_pkg is
  function a_char(c : character) return t_char is
  begin
    if c = '~' then
      return CHAR_ENIE;
    else
      return std_logic_vector(to_unsigned(character'pos(c), 8));
    end if;
  end function;

  function a_texto(s : string) return t_texto is
    variable r : t_texto := (others => '0');
    variable i : natural := 0;
  begin
    assert s'length <= LONG_RESP
      report "a_texto: cadena de mas de 16 caracteres: " & s severity failure;
    for k in s'range loop
      r(r'high - 8*i downto r'high - 8*i - 7) := a_char(s(k));
      i := i + 1;
    end loop;
    return r;
  end function;
end package body;
