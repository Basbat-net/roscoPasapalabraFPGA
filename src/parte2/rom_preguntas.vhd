-- =============================================================================
-- rom_preguntas: memoria de solo lectura con las preguntas, en dos bancos de
-- 25 (banco 0 = PREGUNTAS: 1 jugador y J1; banco 1 = PREGUNTAS_J2: J2).
-- La entrada 'banco' va al final con valor por defecto '0': quien no la
-- conecta ve el banco de siempre.
--
-- Puerto A (juego):  letra -> solucion, audio_ini, audio_len   (1 ciclo de latencia)
-- Puerto B (VGA)  :  letra & txt_col -> txt_char               (1 ciclo de latencia)
--
-- El enunciado es una tabla de 2 x 32 x 64 = 4096 bytes con direccion
-- banco(1 bit) & letra(5 bits) & columna(6 bits). Al leerse con un registro (lectura
-- sincrona), Vivado la mapea en 1 BRAM. La tabla de soluciones es pequeña y
-- va en LUT.
-- =============================================================================
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.pasapalabra_pkg.all;
use work.datos_preguntas_pkg.all;

entity rom_preguntas is
  port ( clk       : in  std_logic;
         letra     : in  unsigned(4 downto 0);
         solucion  : out t_texto;
         audio_ini : out unsigned(18 downto 0);
         audio_len : out unsigned(15 downto 0);   -- en muestras
         txt_col   : in  unsigned(5 downto 0);    -- columna 0..63 del enunciado
         txt_char  : out t_char;
         banco     : in  std_logic := '0' );  -- 0 = jugador 1, 1 = jugador 2
end entity;

architecture rtl of rom_preguntas is
  type t_mem_texto is array (0 to 4095) of t_char;

  -- Construye la memoria de texto en tiempo de elaboracion (no gasta logica).
  function crear_mem_texto return t_mem_texto is
    variable m : t_mem_texto := (others => x"20");  -- espacios
  begin
    for b in 0 to 1 loop
      for l in 0 to N_LETRAS-1 loop
        for c in 0 to LONG_ENUN-1 loop
          m(b*2048 + l*64 + c) := a_char(BANCOS(b)(l).enunciado(c+1));
        end loop;
      end loop;
    end loop;
    return m;
  end function;

  constant MEM_TEXTO : t_mem_texto := crear_mem_texto;

  -- Tabla de letras ya convertida a bits (se calcula al elaborar, en sintesis
  -- queda como un multiplexor de constantes en LUT).
  type t_tabla_sol   is array (0 to 63) of t_texto;                -- banco & letra
  type t_tabla_audio is array (0 to 63) of unsigned(34 downto 0);  -- ini(19) & len(16)
  function crear_sol return t_tabla_sol is
    variable t : t_tabla_sol := (others => (others => '0'));
  begin
    for b in 0 to 1 loop
      for l in 0 to N_LETRAS-1 loop
        t(b*32 + l) := a_texto(BANCOS(b)(l).solucion);
      end loop;
    end loop;
    return t;
  end function;
  function crear_audio return t_tabla_audio is
    variable t : t_tabla_audio := (others => (others => '0'));
  begin
    for b in 0 to 1 loop
      for l in 0 to N_LETRAS-1 loop
        t(b*32 + l) := to_unsigned(BANCOS(b)(l).audio_ini, 19) &
                       to_unsigned(BANCOS(b)(l).audio_len, 16);
      end loop;
    end loop;
    return t;
  end function;
  constant TABLA_SOL   : t_tabla_sol   := crear_sol;
  constant TABLA_AUDIO : t_tabla_audio := crear_audio;
begin

  -- Puerto A: datos de la letra actual para el juego (comparador y audio)
  puerto_a : process (clk)
  begin
    if rising_edge(clk) then
      solucion  <= TABLA_SOL(to_integer(banco & letra));  -- letras 25..31 dan ceros
      audio_ini <= TABLA_AUDIO(to_integer(banco & letra))(34 downto 16);
      audio_len <= TABLA_AUDIO(to_integer(banco & letra))(15 downto 0);
    end if;
  end process;

  -- Puerto B: un caracter del enunciado para la VGA (lectura sincrona -> BRAM)
  puerto_b : process (clk)
  begin
    if rising_edge(clk) then
      txt_char <= MEM_TEXTO(to_integer(banco & letra & txt_col));
    end if;
  end process;

end architecture;
