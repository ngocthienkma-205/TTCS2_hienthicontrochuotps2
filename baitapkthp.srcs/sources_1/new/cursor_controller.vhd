
library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;

entity cursor_controller is
    Port (
        clk             : in  STD_LOGIC;
        rst             : in  STD_LOGIC;

        -- Du lieu di chuyen chuot
        delta_x         : in  STD_LOGIC_VECTOR(7 downto 0);
        delta_y         : in  STD_LOGIC_VECTOR(7 downto 0);
        movement_valid  : in  STD_LOGIC;

        -- Du lieu cuon chuot
        wheel_delta     : in  STD_LOGIC_VECTOR(3 downto 0);
        wheel_valid     : in  STD_LOGIC;

        -- Vi tri con tro
        cursor_x        : out STD_LOGIC_VECTOR(9 downto 0);
        cursor_y        : out STD_LOGIC_VECTOR(9 downto 0);

        -- Vi tri cuon noi dung
        scroll_offset   : out STD_LOGIC_VECTOR(9 downto 0)
    );
end cursor_controller;

architecture Behavioral of cursor_controller is

    signal x_position : integer range 0 to 639 := 320;
    signal y_position : integer range 0 to 479 := 240;

    -- Pham vi cuon: 0 den 520
    -- Vi tri ban dau: 260
    signal scroll_position : integer range 0 to 520 := 260;

    constant SCROLL_STEP : integer := 12;

begin

    cursor_x <= std_logic_vector(
        to_unsigned(x_position, 10)
    );

    cursor_y <= std_logic_vector(
        to_unsigned(y_position, 10)
    );

    scroll_offset <= std_logic_vector(
        to_unsigned(scroll_position, 10)
    );


    process(clk)
        variable x_next      : integer;
        variable y_next      : integer;
        variable scroll_next : integer;
        variable wheel_value : integer;
    begin

        if rising_edge(clk) then

            if rst = '0' then

                x_position <= 320;
                y_position <= 240;

                scroll_position <= 260;

            else

                --------------------------------------------
                -- Dieu khien con tro X/Y
                --------------------------------------------
                if movement_valid = '1' then

                    x_next :=
                        x_position +
                        to_integer(signed(delta_x));

                    y_next :=
                        y_position -
                        to_integer(signed(delta_y));

                    -- Gioi han X
                    if x_next < 0 then
                        x_position <= 0;

                    elsif x_next > 639 then
                        x_position <= 639;

                    else
                        x_position <= x_next;

                    end if;

                    -- Gioi han Y
                    if y_next < 0 then
                        y_position <= 0;

                    elsif y_next > 479 then
                        y_position <= 479;

                    else
                        y_position <= y_next;

                    end if;

                end if;


                --------------------------------------------
                -- Dieu khien cuon noi dung bang wheel
                --------------------------------------------
                if wheel_valid = '1' then

                    wheel_value :=
                        to_integer(signed(wheel_delta));

                    scroll_next :=
                        scroll_position +
                        wheel_value * SCROLL_STEP;

                    -- Gioi han vi tri cuon
                    if scroll_next < 0 then

                        scroll_position <= 0;

                    elsif scroll_next > 520 then

                        scroll_position <= 520;

                    else

                        scroll_position <= scroll_next;

                    end if;

                end if;

            end if;
        end if;
    end process;

end Behavioral;
