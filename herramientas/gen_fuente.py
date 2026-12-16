#!/usr/bin/env python3
"""Genera src/rom_fuente.vhd a partir de una fuente de consola Linux (PSF 8x16).

Uso:  python3 gen_fuente.py /usr/share/consolefonts/Lat15-TerminusBoldVGA16.psf.gz ../src/rom_fuente.vhd

Mete los glifos de ASCII 32..126 y la Ñ en el codigo x"D1" (Latin-1).
El resto de codigos quedan a cero (en blanco). Direccion = codigo(8) & fila(4).
"""
import gzip
import sys


def leer_psf(ruta):
    datos = gzip.open(ruta).read() if ruta.endswith(".gz") else open(ruta, "rb").read()
    if datos[:2] == b"\x36\x04":                       # PSF1
        modo, alto = datos[2], datos[3]
        n = 512 if modo & 1 else 256
        ancho, tam, ini = 8, alto, 4
        glifos = [datos[ini + i * tam: ini + (i + 1) * tam] for i in range(n)]
        mapa, p = {}, ini + n * tam
        if modo & 2:                                   # tabla unicode
            for i in range(n):
                while True:
                    u = int.from_bytes(datos[p:p + 2], "little"); p += 2
                    if u == 0xFFFF:
                        break
                    if u != 0xFFFE:
                        mapa.setdefault(u, i)
        return ancho, alto, glifos, mapa
    if datos[:4] == b"\x72\xb5\x4a\x86":               # PSF2
        cab = [int.from_bytes(datos[4 * k:4 * k + 4], "little") for k in range(8)]
        _, tam_cab, flags, n, tam, alto, ancho = cab[1:]
        glifos = [datos[tam_cab + i * tam: tam_cab + (i + 1) * tam] for i in range(n)]
        mapa, p = {}, tam_cab + n * tam
        if flags & 1:
            for i in range(n):
                while datos[p] != 0xFF:
                    if datos[p] == 0xFE:
                        p += 1
                        continue
                    # un caracter UTF-8
                    b = datos[p]
                    l = 1 if b < 0x80 else 2 if b < 0xE0 else 3 if b < 0xF0 else 4
                    mapa.setdefault(ord(datos[p:p + l].decode("utf-8")), i)
                    p += l
                p += 1
        return ancho, alto, glifos, mapa
    raise SystemExit("formato PSF desconocido")


def main():
    ancho, alto, glifos, mapa = leer_psf(sys.argv[1])
    assert ancho == 8 and alto == 16, "hace falta una fuente 8x16"
    rom = [0] * 4096
    codigos = list(range(32, 127)) + [0xD1]
    for c in codigos:
        g = glifos[mapa.get(c, c)]
        for f in range(16):
            rom[c * 16 + f] = g[f]
    lineas = []
    for c in codigos:
        filas = ", ".join('x"%02X"' % rom[c * 16 + f] for f in range(16))
        nombre = "Ñ" if c == 0xD1 else ("espacio" if c == 32 else chr(c))
        lineas.append('    16#%03X# => (%s),  -- %s' % (c, filas, nombre))
    tabla = "\n".join(lineas)
    vhd = f'''-- =============================================================================
-- rom_fuente: glifos de 8x16 pixeles (ASCII 32..126 y Ñ en x"D1").
-- FICHERO GENERADO por herramientas/gen_fuente.py a partir de
-- {sys.argv[1].split("/")[-1]}. No lo edites a mano.
--
-- Cada caracter son 16 filas de 8 bits; el bit 7 es el pixel de la izquierda.
-- Dos puertos de lectura sincronos (1 ciclo de latencia) -> Vivado la mete en
-- 1 BRAM de doble puerto: el puerto A lo usa el texto y el B las letras del rosco.
-- Direccion = codigo(8 bits) & fila(4 bits) = 12 bits = 4096 bytes.
-- =============================================================================
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity rom_fuente is
  port ( clk     : in  std_logic;
         dir_a   : in  unsigned(11 downto 0);
         dato_a  : out std_logic_vector(7 downto 0);
         dir_b   : in  unsigned(11 downto 0);
         dato_b  : out std_logic_vector(7 downto 0) );
end entity;

architecture rtl of rom_fuente is
  type t_glifo is array (0 to 15) of std_logic_vector(7 downto 0);
  type t_glifos is array (0 to 255) of t_glifo;
  constant GLIFOS : t_glifos := (
{tabla}
    others => (others => x"00"));

  -- Aplana la tabla a 4096 bytes (se calcula al elaborar, no gasta logica)
  type t_mem is array (0 to 4095) of std_logic_vector(7 downto 0);
  function aplanar return t_mem is
    variable m : t_mem;
  begin
    for c in 0 to 255 loop
      for f in 0 to 15 loop
        m(c*16 + f) := GLIFOS(c)(f);
      end loop;
    end loop;
    return m;
  end function;
  constant MEM : t_mem := aplanar;
begin
  process (clk)
  begin
    if rising_edge(clk) then
      dato_a <= MEM(to_integer(dir_a));
      dato_b <= MEM(to_integer(dir_b));
    end if;
  end process;
end architecture;
'''
    open(sys.argv[2], "w", encoding="utf-8").write(vhd)
    print("escrito", sys.argv[2], "con", len(codigos), "glifos")


if __name__ == "__main__":
    main()
