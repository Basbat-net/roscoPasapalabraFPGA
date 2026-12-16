-- =============================================================================
-- tb_utilidades_pkg: procedimientos de simulacion que hacen de "teclado" y de
-- "PC" para los testbenches de la parte 3 y del sistema completo.
--   ps2_byte   : manda un byte por PS/2 como lo haria el teclado
--   ps2_tecla  : pulsa y suelta una tecla (make code, F0, make code)
--   uart_byte  : manda un byte 8N1 por la UART
--   codigo_ps2 : caracter -> codigo de tecla (inverso del decodificador)
-- =============================================================================
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

package tb_utilidades_pkg is
  procedure ps2_byte(signal c, d : out std_logic; b : std_logic_vector(7 downto 0);
                     semiperiodo : time; paridad_mala : boolean := false);
  procedure ps2_tecla(signal c, d : out std_logic; codigo : std_logic_vector(7 downto 0);
                      semiperiodo : time; extendida : boolean := false);
  procedure uart_byte(signal rx : out std_logic; b : std_logic_vector(7 downto 0);
                      t_bit : time);
  function codigo_ps2(ch : character) return std_logic_vector;
end package;

package body tb_utilidades_pkg is
  procedure ps2_byte(signal c, d : out std_logic; b : std_logic_vector(7 downto 0);
                     semiperiodo : time; paridad_mala : boolean := false) is
    variable trama : std_logic_vector(10 downto 0);
    variable p : std_logic := '1';
  begin
    for i in 0 to 7 loop p := p xor b(i); end loop;   -- paridad impar
    if paridad_mala then p := not p; end if;
    trama := '1' & p & b & '0';                         -- stop, paridad, dato, start
    for i in 0 to 10 loop
      d <= trama(i);
      wait for semiperiodo;
      c <= '0';                                         -- el FPGA lee en la bajada
      wait for semiperiodo;
      c <= '1';
    end loop;
    d <= '1';
    wait for 4*semiperiodo;                             -- pausa entre bytes
  end procedure;

  procedure ps2_tecla(signal c, d : out std_logic; codigo : std_logic_vector(7 downto 0);
                      semiperiodo : time; extendida : boolean := false) is
  begin
    if extendida then ps2_byte(c, d, x"E0", semiperiodo); end if;
    ps2_byte(c, d, codigo, semiperiodo);                -- pulsar
    if extendida then ps2_byte(c, d, x"E0", semiperiodo); end if;
    ps2_byte(c, d, x"F0", semiperiodo);                 -- soltar
    ps2_byte(c, d, codigo, semiperiodo);
  end procedure;

  procedure uart_byte(signal rx : out std_logic; b : std_logic_vector(7 downto 0);
                      t_bit : time) is
  begin
    rx <= '0'; wait for t_bit;                          -- start
    for i in 0 to 7 loop rx <= b(i); wait for t_bit; end loop;
    rx <= '1'; wait for 2*t_bit;                        -- stop (+ hueco)
  end procedure;

  function codigo_ps2(ch : character) return std_logic_vector is
  begin
    case ch is
      when 'A' => return x"1C"; when 'B' => return x"32"; when 'C' => return x"21";
      when 'D' => return x"23"; when 'E' => return x"24"; when 'F' => return x"2B";
      when 'G' => return x"34"; when 'H' => return x"33"; when 'I' => return x"43";
      when 'J' => return x"3B"; when 'K' => return x"42"; when 'L' => return x"4B";
      when 'M' => return x"3A"; when 'N' => return x"31"; when '~' => return x"4C";
      when 'O' => return x"44"; when 'P' => return x"4D"; when 'Q' => return x"15";
      when 'R' => return x"2D"; when 'S' => return x"1B"; when 'T' => return x"2C";
      when 'U' => return x"3C"; when 'V' => return x"2A"; when 'W' => return x"1D";
      when 'X' => return x"22"; when 'Y' => return x"35"; when 'Z' => return x"1A";
      when ' ' => return x"29";
      when others => report "codigo_ps2: caracter sin tecla" severity failure;
                     return x"00";
    end case;
  end function;
end package body;
