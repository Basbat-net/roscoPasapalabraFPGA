-- =============================================================================
-- buscador_siguiente: busca la proxima letra que aun se puede jugar
-- (PENDIENTE o PASADA), empezando en actual+1 y dando la vuelta al rosco.
-- Mira como maximo 25 posiciones, una por ciclo (la ultima es la propia
-- letra actual). Si ninguna vale, encontrada = '0' -> se acabo el rosco.
--
-- FSM de Moore de 2 estados: REPOSO y BUSCANDO.
--   hecho      : pulso de 1 ciclo al terminar
--   siguiente  : indice encontrado (valido cuando hecho = '1')
-- =============================================================================
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.pasapalabra_pkg.all;

entity buscador_siguiente is
  port ( clk, rst   : in  std_logic;
         buscar     : in  std_logic;   -- pulso
         actual     : in  unsigned(4 downto 0);
         rosco      : in  t_rosco;
         siguiente  : out unsigned(4 downto 0);
         encontrada : out std_logic;
         hecho      : out std_logic );
end entity;

architecture rtl of buscador_siguiente is
  type t_est is (REPOSO, BUSCANDO);
  signal est    : t_est;
  signal indice : unsigned(4 downto 0);   -- posicion que se mira este ciclo
  signal vistas : unsigned(4 downto 0);   -- cuantas posiciones llevamos

  -- (x + 1) mod 25
  function inc_circular(x : unsigned(4 downto 0)) return unsigned is
  begin
    if x >= N_LETRAS-1 then
      return to_unsigned(0, 5);
    else
      return x + 1;
    end if;
  end function;
begin
  process (clk)
    variable e : t_estado;
  begin
    if rising_edge(clk) then
      hecho <= '0';
      if rst = '1' then
        est        <= REPOSO;
        indice     <= (others => '0');
        vistas     <= (others => '0');
        siguiente  <= (others => '0');
        encontrada <= '0';
      else
        case est is
          when REPOSO =>
            if buscar = '1' then
              indice <= inc_circular(actual);
              vistas <= (others => '0');
              est    <= BUSCANDO;
            end if;

          when BUSCANDO =>
            e := rosco(to_integer(indice));
            if e = PENDIENTE or e = PASADA then
              siguiente  <= indice;
              encontrada <= '1';
              hecho      <= '1';
              est        <= REPOSO;
            elsif vistas = N_LETRAS-1 then        -- 25 vistas sin exito
              encontrada <= '0';
              hecho      <= '1';
              est        <= REPOSO;
            else
              indice <= inc_circular(indice);
              vistas <= vistas + 1;
            end if;
        end case;
      end if;
    end if;
  end process;
end architecture;
