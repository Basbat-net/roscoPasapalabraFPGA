-- =============================================================================
-- decodificador_teclado: convierte los codigos de tecla PS/2 (Scan Code Set 2)
-- en ordenes para el juego.
--
-- Cuando se pulsa una tecla el teclado manda su "make code" (p. ej. 1C = A).
-- Si se mantiene pulsada lo repite (~10 veces/s). Al soltarla manda F0 + codigo
-- ("break code"). Algunas teclas llevan delante E0 (extendidas: Intro del
-- teclado numerico, flechas...).
--   -> Solo nos interesa la PULSACION: tras F0 se ignora el siguiente byte.
--
-- Teclas que entiende (codigo de posicion fisica; teclado espanol):
--   A..Z           -> letra (ASCII mayuscula), pulso 'nueva_letra'
--   Ñ (4C)         -> x"D1"
--   Intro (5A, tambien E0 5A del teclado numerico) -> pulso 'enter'
--   Espacio (29)   -> pulso 'pasar'  (pasapalabra)
--   Retroceso (66) -> pulso 'borrar'
-- El resto se ignora.
-- =============================================================================
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.pasapalabra_pkg.all;

entity decodificador_teclado is
  port ( clk, rst    : in  std_logic;
         dato        : in  std_logic_vector(7 downto 0);   -- del receptor_ps2
         valido      : in  std_logic;
         nueva_letra : out std_logic;   -- pulsos de 1 ciclo
         letra       : out t_char;
         enter       : out std_logic;
         pasar       : out std_logic;
         borrar      : out std_logic );
end entity;

architecture rtl of decodificador_teclado is
  signal rompe     : std_logic := '0';   -- se ha recibido F0 (tecla soltada)
  signal extendida : std_logic := '0';   -- se ha recibido E0

  -- Tabla codigo PS/2 -> ASCII (x"00" = no es una letra)
  function a_ascii(c : std_logic_vector(7 downto 0)) return t_char is
  begin
    case c is
      when x"1C" => return x"41"; -- A
      when x"32" => return x"42"; -- B
      when x"21" => return x"43"; -- C
      when x"23" => return x"44"; -- D
      when x"24" => return x"45"; -- E
      when x"2B" => return x"46"; -- F
      when x"34" => return x"47"; -- G
      when x"33" => return x"48"; -- H
      when x"43" => return x"49"; -- I
      when x"3B" => return x"4A"; -- J
      when x"42" => return x"4B"; -- K
      when x"4B" => return x"4C"; -- L
      when x"3A" => return x"4D"; -- M
      when x"31" => return x"4E"; -- N
      when x"4C" => return x"D1"; -- Ñ (tecla a la derecha de la L)
      when x"44" => return x"4F"; -- O
      when x"4D" => return x"50"; -- P
      when x"15" => return x"51"; -- Q
      when x"2D" => return x"52"; -- R
      when x"1B" => return x"53"; -- S
      when x"2C" => return x"54"; -- T
      when x"3C" => return x"55"; -- U
      when x"2A" => return x"56"; -- V
      when x"1D" => return x"57"; -- W
      when x"22" => return x"58"; -- X
      when x"35" => return x"59"; -- Y
      when x"1A" => return x"5A"; -- Z
      when others => return x"00";
    end case;
  end function;
begin
  process (clk)
    variable ascii : t_char;
  begin
    if rising_edge(clk) then
      nueva_letra <= '0'; enter <= '0'; pasar <= '0'; borrar <= '0';
      if rst = '1' then
        rompe <= '0'; extendida <= '0'; letra <= x"00";
      elsif valido = '1' then
        if dato = x"F0" then
          rompe <= '1';
        elsif dato = x"E0" then
          extendida <= '1';
        else
          if rompe = '0' then              -- es una pulsacion
            ascii := a_ascii(dato);
            if dato = x"5A" then
              enter <= '1';                -- Intro normal o del teclado numerico
            elsif extendida = '0' then     -- las demas extendidas se ignoran
              if dato = x"29" then pasar  <= '1';
              elsif dato = x"66" then borrar <= '1';
              elsif ascii /= x"00" then
                letra <= ascii; nueva_letra <= '1';
              end if;
            end if;
          end if;
          rompe <= '0'; extendida <= '0';  -- fin de la secuencia
        end if;
      end if;
    end if;
  end process;
end architecture;
