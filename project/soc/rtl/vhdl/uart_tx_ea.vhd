-- SPDX-FileCopyrightText: 2026 Simon Dorrer and Harald Pretl
-- SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
-- UART transmitter, 8 data bits, no parity, one stop bit (8N1), least
-- significant bit first. Each bit lasts div_i clock cycles. A start while
-- busy_o is low takes data_i, a start while busy_o is high is ignored.

library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity uart_tx is
  port(
    clk_i   : in  std_logic;
    rst_i   : in  std_logic;
    div_i   : in  std_logic_vector(15 downto 0);
    start_i : in  std_logic;
    data_i  : in  std_logic_vector(7 downto 0);
    busy_o  : out std_logic;
    tx_o    : out std_logic
  );
end entity uart_tx;

architecture rtl of uart_tx is

  subtype t_bits is unsigned(3 downto 0);
  subtype t_count is unsigned(15 downto 0);

  -- Start bit, 8 data bits and stop bit
  constant C_FRAME_BITS : t_bits := to_unsigned(10, t_bits'length);

  -- Stop bit, data and start bit, sent from bit 0
  signal shift      : std_logic_vector(9 downto 0);
  signal next_shift : std_logic_vector(9 downto 0);
  -- Bits left to send
  signal bits       : t_bits;
  signal next_bits  : t_bits;
  -- Clock cycles left in the current bit
  signal count      : t_count;
  signal next_count : t_count;

begin

  reg_proc: process(rst_i, clk_i) is
  begin
    if rst_i = '1' then
      shift <= (others => '1');
      bits <= (others => '0');
      count <= (others => '0');
    elsif rising_edge(clk_i) then
      shift <= next_shift;
      bits <= next_bits;
      count <= next_count;
    end if;
  end process reg_proc;

  -- Frame and bit timing
  -- =====================================================
  tx_logic: process(shift, bits, count, div_i, start_i, data_i) is
  begin
    next_shift <= shift;
    next_bits <= bits;
    next_count <= count;
    if bits = 0 then
      if start_i = '1' then
        next_shift <= '1' & data_i & '0';
        next_bits <= C_FRAME_BITS;
        next_count <= unsigned(div_i) - 1;
      end if;
    elsif count /= 0 then
      next_count <= count - 1;
    else
      next_shift <= '1' & shift(9 downto 1);
      next_bits <= bits - 1;
      next_count <= unsigned(div_i) - 1;
    end if;
  end process tx_logic;
  -- =====================================================

  busy_o <= '1' when bits /= 0 else '0';
  tx_o <= shift(0);

end architecture rtl;
