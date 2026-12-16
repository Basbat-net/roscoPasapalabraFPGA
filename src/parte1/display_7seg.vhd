-- =============================================================================
-- display_7seg: los 8 digitos de la placa, multiplexados.
--
--   digitos 7..5 : segundos que quedan (000..150)
--   digito  4    : apagado en modo 1 jugador; en 1 contra 1, el jugador del
--                  turno (1 o 2)
--   digitos 3..2 : aciertos (00..25)
--   digitos 1..0 : fallos   (00..25)
--
-- Solo se enciende un digito cada vez; con ce_1khz se pasa al siguiente cada
-- 1 ms, asi que cada digito se refresca a 125 Hz y el ojo los ve todos fijos.
-- Anodos y segmentos son activos a nivel bajo. seg(0) = CA ... seg(6) = CG.
-- =============================================================================
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity display_7seg is
  port ( clk, rst : in  std_logic;
         ce_1khz  : in  std_logic;
         segundos : in  unsigned(7 downto 0);
         aciertos : in  unsigned(4 downto 0);
         fallos   : in  unsigned(4 downto 0);
         jugador  : in  unsigned(1 downto 0) := "00";       -- 0 = apagado, 1 o 2
         an       : out std_logic_vector(7 downto 0);   -- activos a nivel bajo
         seg      : out std_logic_vector(6 downto 0) ); -- CA..CG, activos a nivel bajo
end entity;

architecture rtl of display_7seg is
  signal sel : unsigned(2 downto 0);   -- digito que se enciende ahora

  -- Binario (8 bits) a 3 cifras BCD ("suma 3 y desplaza")
  function a_bcd(v : unsigned(7 downto 0)) return unsigned is
    variable b : unsigned(11 downto 0) := (others => '0');
  begin
    for i in 7 downto 0 loop
      if b(3 downto 0)  > 4 then b(3 downto 0)  := b(3 downto 0)  + 3; end if;
      if b(7 downto 4)  > 4 then b(7 downto 4)  := b(7 downto 4)  + 3; end if;
      if b(11 downto 8) > 4 then b(11 downto 8) := b(11 downto 8) + 3; end if;
      b := b(10 downto 0) & v(i);
    end loop;
    return b;
  end function;

  -- Cifra -> segmentos encendidos (bit 0 = a ... bit 6 = g), activo a nivel ALTO
  function segmentos(d : unsigned(3 downto 0)) return std_logic_vector is
  begin
    case to_integer(d) is              --   gfedcba
      when 0 => return "0111111";
      when 1 => return "0000110";
      when 2 => return "1011011";
      when 3 => return "1001111";
      when 4 => return "1100110";
      when 5 => return "1101101";
      when 6 => return "1111101";
      when 7 => return "0000111";
      when 8 => return "1111111";
      when 9 => return "1101111";
      when others => return "0000000";  -- apagado
    end case;
  end function;

  signal bcd_seg, bcd_aci, bcd_fal : unsigned(11 downto 0);
begin

  process (clk)
    variable d : unsigned(3 downto 0);
  begin
    if rising_edge(clk) then
      bcd_seg <= a_bcd(segundos);
      bcd_aci <= a_bcd(resize(aciertos, 8));
      bcd_fal <= a_bcd(resize(fallos, 8));

      if rst = '1' then
        sel <= (others => '0');
        an  <= (others => '1');
        seg <= (others => '1');
      else
        if ce_1khz = '1' then
          sel <= sel + 1;
        end if;
        case to_integer(sel) is
          when 7 => d := bcd_seg(11 downto 8);
          when 6 => d := bcd_seg(7 downto 4);
          when 5 => d := bcd_seg(3 downto 0);
          when 3 => d := bcd_aci(7 downto 4);
          when 2 => d := bcd_aci(3 downto 0);
          when 1 => d := bcd_fal(7 downto 4);
          when 0 => d := bcd_fal(3 downto 0);
          when 4 =>                     -- jugador del turno (0 = apagado)
            if jugador = 0 then d := x"F"; else d := resize(jugador, 4); end if;
          when others => d := x"F";
        end case;
        an <= (others => '1');
        an(to_integer(sel)) <= '0';
        seg <= not segmentos(d);
      end if;
    end if;
  end process;

end architecture;
