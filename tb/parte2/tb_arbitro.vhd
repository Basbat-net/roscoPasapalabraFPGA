-- Testbench de arbitro: prueba los tres criterios (aciertos, fallos, empate)
-- y, ademas, TODAS las combinaciones posibles de 0..25 contra un modelo.
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.pasapalabra_pkg.all;

entity tb_arbitro is end entity;

architecture sim of tb_arbitro is
  signal a1, f1, a2, f2 : unsigned(4 downto 0) := (others => '0');
  signal ganador : t_ganador;
begin
  dut : entity work.arbitro
    port map ( aciertos_j1 => a1, fallos_j1 => f1,
               aciertos_j2 => a2, fallos_j2 => f2, ganador => ganador );

  process
    procedure probar(ac1, fa1, ac2, fa2 : natural; esperado : t_ganador; que : string) is
    begin
      a1 <= to_unsigned(ac1, 5); f1 <= to_unsigned(fa1, 5);
      a2 <= to_unsigned(ac2, 5); f2 <= to_unsigned(fa2, 5);
      wait for 1 ns;
      assert ganador = esperado report "arbitro: " & que severity error;
    end procedure;
    variable esperado : t_ganador;
    variable errores  : natural := 0;
  begin
    -- casos de la explicacion
    probar(20, 5, 18, 0, GANA_J1, "mas aciertos gana aunque tenga mas fallos");
    probar(10, 0, 11, 9, GANA_J2, "mas aciertos gana (J2)");
    probar(15, 2, 15, 4, GANA_J1, "empate a aciertos: menos fallos (J1)");
    probar(15, 4, 15, 2, GANA_J2, "empate a aciertos: menos fallos (J2)");
    probar(15, 3, 15, 3, EMPATE,  "mismos aciertos y fallos: empate");
    probar( 0, 0,  0, 0, EMPATE,  "nadie contesta: empate");
    probar(25, 0, 24, 1, GANA_J1, "rosco perfecto");

    -- barrido completo contra el modelo (25 x 25 aciertos, fallos 0..3)
    for ac1 in 0 to 25 loop
      for ac2 in 0 to 25 loop
        for fa1 in 0 to 3 loop
          for fa2 in 0 to 3 loop
            if    ac1 > ac2 then esperado := GANA_J1;
            elsif ac2 > ac1 then esperado := GANA_J2;
            elsif fa1 < fa2 then esperado := GANA_J1;
            elsif fa2 < fa1 then esperado := GANA_J2;
            else                 esperado := EMPATE;
            end if;
            a1 <= to_unsigned(ac1, 5); f1 <= to_unsigned(fa1, 5);
            a2 <= to_unsigned(ac2, 5); f2 <= to_unsigned(fa2, 5);
            wait for 1 ns;
            if ganador /= esperado then errores := errores + 1; end if;
          end loop;
        end loop;
      end loop;
    end loop;
    assert errores = 0 report "arbitro: " & integer'image(errores) & " fallos en el barrido" severity error;

    report "tb_arbitro: FIN de la simulacion" severity note;
    wait;
  end process;
end architecture;
