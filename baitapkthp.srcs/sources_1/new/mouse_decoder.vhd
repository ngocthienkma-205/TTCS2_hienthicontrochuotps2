library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;

entity mouse_decoder is
    generic (
        -- Dang giua goi ma qua so chu ky nay khong co byte moi thi bo goi.
        -- 100000 chu ky = 4 ms o 25 MHz.
        RESYNC_CYCLES : positive := 100000
    );
    Port (
        clk             : in  STD_LOGIC;
        rst             : in  STD_LOGIC;

        data_in         : in  STD_LOGIC_VECTOR(7 downto 0);
        data_valid      : in  STD_LOGIC;

        wheel_enable    : in  STD_LOGIC;

        left_button    : out STD_LOGIC;
        right_button   : out STD_LOGIC;
        middle_button  : out STD_LOGIC;

        delta_x         : out STD_LOGIC_VECTOR(7 downto 0);
        delta_y         : out STD_LOGIC_VECTOR(7 downto 0);

        wheel_delta     : out STD_LOGIC_VECTOR(3 downto 0);
        wheel_valid     : out STD_LOGIC;

        x_overflow      : out STD_LOGIC;
        y_overflow      : out STD_LOGIC;
        packet_valid    : out STD_LOGIC;
        movement_valid  : out STD_LOGIC
    );
end mouse_decoder;

architecture Behavioral of mouse_decoder is

    signal packet_count : integer range 0 to 3 := 0;

    signal header_reg : STD_LOGIC_VECTOR(7 downto 0) := (others => '0');
    signal x_reg      : STD_LOGIC_VECTOR(7 downto 0) := (others => '0');

    signal idle_cnt   : integer range 0 to RESYNC_CYCLES := 0;

    -- Gia tri that la 9 bit (bit dau nam o header). Bao hoa ve -128..127.
    function sat8(
        sign_bit : STD_LOGIC;
        value    : STD_LOGIC_VECTOR(7 downto 0)
    ) return STD_LOGIC_VECTOR is
    begin
        if sign_bit = '0' and value(7) = '1' then
            return x"7F";          -- +128..+255
        elsif sign_bit = '1' and value(7) = '0' then
            return x"80";          -- -256..-129
        else
            return value;
        end if;
    end function;

begin

    process(clk)
    begin
        if rising_edge(clk) then

            if rst = '0' then

                packet_count <= 0;
                idle_cnt     <= 0;

                header_reg <= (others => '0');
                x_reg      <= (others => '0');

                left_button   <= '0';
                right_button  <= '0';
                middle_button <= '0';

                delta_x <= (others => '0');
                delta_y <= (others => '0');

                wheel_delta <= (others => '0');
                wheel_valid <= '0';

                x_overflow <= '0';
                y_overflow <= '0';

                packet_valid   <= '0';
                movement_valid <= '0';

            else

                packet_valid   <= '0';
                movement_valid <= '0';
                wheel_valid    <= '0';

                if data_valid = '1' then

                    idle_cnt <= 0;

                    case packet_count is

                        when 0 =>
                            if data_in(3) = '1' then
                                header_reg   <= data_in;
                                packet_count <= 1;
                            end if;

                        when 1 =>
                            x_reg        <= data_in;
                            packet_count <= 2;

                        when 2 =>
                            delta_x <= sat8(header_reg(4), x_reg);
                            delta_y <= sat8(header_reg(5), data_in);

                            left_button   <= header_reg(0);
                            right_button  <= header_reg(1);
                            middle_button <= header_reg(2);

                            x_overflow <= header_reg(6);
                            y_overflow <= header_reg(7);

                            if wheel_enable = '1' then

                                packet_count <= 3;

                            else

                                packet_valid <= '1';

                                if header_reg(6) = '0' and
                                   header_reg(7) = '0' then
                                    movement_valid <= '1';
                                end if;

                                packet_count <= 0;

                            end if;

                        when 3 =>
                            wheel_delta  <= data_in(3 downto 0);
                            wheel_valid  <= '1';
                            packet_valid <= '1';

                            if header_reg(6) = '0' and
                               header_reg(7) = '0' then
                                movement_valid <= '1';
                            end if;

                            packet_count <= 0;

                    end case;

                else

                    if packet_count /= 0 then
                        if idle_cnt >= RESYNC_CYCLES - 1 then
                            packet_count <= 0;
                            idle_cnt     <= 0;
                        else
                            idle_cnt <= idle_cnt + 1;
                        end if;
                    else
                        idle_cnt <= 0;
                    end if;

                end if;

            end if;
        end if;
    end process;

end Behavioral;