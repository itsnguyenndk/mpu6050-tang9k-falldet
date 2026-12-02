module top(
    input clk,
    input btn_s1,
    input btn_s2,

    output reg [5:0] led_n,
    inout wire sda,
    inout wire scl
);

    reg signed [15:0] ax, ay, az;
    wire fall_detected;
    wire data_ready;

    mpu6050io ioctrl (
        .clk(clk),
        .btn_s1(btn_s1),
        .btn_s2(btn_s2),
        .sda(sda),
        .scl(scl),
        .ax(ax),
        .ay(ay),
        .az(az),
        .dbg_state(dbg_state),
        .data_ready(data_ready)
    );

    falldet detector (
        .clk(clk),
        .btn_s1(btn_s1),
        .btn_s2(btn_s2),
        .data_ready(data_ready),
        .ax(ax),
        .ay(ay),
        .az(az),
        .led_n(led_n),
        .fall_detected()
    );
    
endmodule
