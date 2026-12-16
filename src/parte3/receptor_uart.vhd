-- =============================================================================
-- receptor_uart: PLAN B. Recibe bytes del PC por el cable USB de programacion
-- (la placa tiene un puente USB-UART FTDI; el pin UART_TXD_IN = C4 trae lo que
-- el PC transmite). Formato 8N1: start(0), 8 bits LSB primero, stop(1).
--
-- Funcionamiento: espera el flanco de bajada del bit de start, se coloca en la
-- MITAD del bit (media duracion de bit), comprueba que sigue a 0 y luego toma
-- una muestra cada duracion de bit. Si el stop no es 1, se descarta el byte.
-- =============================================================================
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity receptor_uart is
  generic ( CLK_HZ : positive := 100_000_000;
            BAUD   : positive := 115_200 );
  port ( clk, rst : in  std_logic;
         rx       : in  std_logic;
         dato     : out std_logic_vector(7 downto 0);
         valido   : out std_logic );
end entity;

architecture rtl of receptor_uart is
  constant CICLOS_BIT : positive := CLK_HZ / BAUD;    -- 868 a 115200 baudios
  type t_est is (REPOSO, START, BITS, STOP);
  signal est   : t_est := REPOSO;
  signal s1, s2 : std_logic := '1';
  signal cnt   : natural range 0 to CICLOS_BIT-1 := 0;
  signal nbit  : natural range 0 to 7 := 0;
  signal regd  : std_logic_vector(7 downto 0) := (others => '0');
begin
  process (clk)
  begin
    if rising_edge(clk) then
      s1 <= rx; s2 <= s1;                 -- sincronizador
      valido <= '0';
      if rst = '1' then
        est <= REPOSO; cnt <= 0; nbit <= 0;
      else
        case est is
          when REPOSO =>
            cnt <= 0;
            if s2 = '0' then est <= START; end if;
          when START =>                   -- espera media duracion de bit
            if cnt = CICLOS_BIT/2 then
              cnt <= 0;
              if s2 = '0' then est <= BITS; nbit <= 0;
              else             est <= REPOSO;            -- era un pico
              end if;
            else
              cnt <= cnt + 1;
            end if;
          when BITS =>
            if cnt = CICLOS_BIT-1 then
              cnt  <= 0;
              regd <= s2 & regd(7 downto 1);             -- LSB primero
              if nbit = 7 then est <= STOP;
              else nbit <= nbit + 1; end if;
            else
              cnt <= cnt + 1;
            end if;
          when STOP =>
            if cnt = CICLOS_BIT-1 then
              cnt <= 0;
              est <= REPOSO;
              if s2 = '1' then dato <= regd; valido <= '1'; end if;
            else
              cnt <= cnt + 1;
            end if;
        end case;
      end if;
    end if;
  end process;
end architecture;
