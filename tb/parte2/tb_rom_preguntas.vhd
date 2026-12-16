-- Testbench de rom_preguntas: soluciones, enie, enunciados y letras inexistentes,
-- en los dos bancos (banco 0 = PREGUNTAS, banco 1 = PREGUNTAS_J2).
-- Compara la ROM con datos_preguntas_pkg, asi que sigue valiendo si cambiais
-- las preguntas (preguntas.csv + herramientas/generar_preguntas.py).
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.pasapalabra_pkg.all;
use work.datos_preguntas_pkg.all;

entity tb_rom_preguntas is end entity;

architecture sim of tb_rom_preguntas is
  signal clk : std_logic := '0';
  signal letra : unsigned(4 downto 0) := (others => '0');
  signal txt_col : unsigned(5 downto 0) := (others => '0');
  signal solucion : t_texto;
  signal audio_ini : unsigned(18 downto 0);
  signal audio_len : unsigned(15 downto 0);
  signal txt_char : t_char;
  signal fin_sim : boolean := false;
  signal banco : std_logic := '0';

  -- pone letra/columna y espera los 2 flancos (1 de latencia + margen)
  procedure leer(l, c : natural; signal sl : out unsigned; signal sc : out unsigned;
                 signal ck : in std_logic) is
  begin
    sl <= to_unsigned(l, 5); sc <= to_unsigned(c, 6);
    wait until rising_edge(ck); wait until rising_edge(ck); wait for 1 ns;
  end procedure;
begin
  clk <= not clk after 5 ns when not fin_sim;

  dut : entity work.rom_preguntas
    port map ( clk, letra, solucion, audio_ini, audio_len, txt_col, txt_char, banco );

  estimulos : process
  begin
    -- Los 2 bancos, las 25 letras: solucion completa y las 64 columnas del enunciado
    for b in 0 to 1 loop
      banco <= '1' when b = 1 else '0';
      for l in 0 to N_LETRAS-1 loop
      for c in 0 to LONG_ENUN-1 loop
        leer(l, c, letra, txt_col, clk);
        assert txt_char = a_char(BANCOS(b)(l).enunciado(c+1))
          report "enunciado: banco " & integer'image(b) & " letra " & integer'image(l) & " columna " & integer'image(c) severity error;
        if c = 0 then
          for k in 0 to LONG_RESP-1 loop
            assert solucion(127-8*k downto 120-8*k) = a_char(BANCOS(b)(l).solucion(k+1))
              report "solucion: banco " & integer'image(b) & " letra " & integer'image(l) & " caracter " & integer'image(k) severity error;
          end loop;
          assert audio_len = to_unsigned(BANCOS(b)(l).audio_len, 16) report "audio_len" severity error;
        end if;
      end loop;
    end loop;
    end loop;
    banco <= '0';

    -- La solucion de la enie: '~' del fichero debe salir como x"D1"
    leer(13, 0, letra, txt_col, clk);
    assert solucion(127 downto 120) = CHAR_ENIE or PREGUNTAS(13).solucion(1) /= '~'
      report "la enie de la solucion deberia ser D1" severity error;

    leer(30, 0, letra, txt_col, clk);                   -- no existe
    assert solucion = (t_texto'range => '0') report "letra 30 deberia dar ceros" severity error;
    assert txt_char = x"20" report "letra 30 deberia dar espacios" severity error;

    report "tb_rom_preguntas: FIN de la simulacion" severity note;
    fin_sim <= true; wait;
  end process;
end architecture;
