//I2C Controller
module iic_controller(
    input  wire        clk,
    input  wire        rst,
    input  wire [6:0]  slave_addr,
    input  wire [7:0]  data,
    inout  wire        sda,
    output reg         scl
);

    // STATES
    localparam IDLE            = 4'd0;
    localparam START           = 4'd1;
    localparam SEND_SLAVE_ADDR = 4'd2;
    localparam ACK_WAIT        = 4'd3;
    localparam SEND_RW_BIT     = 4'd4;
    localparam SEND_DATA       = 4'd5;
    localparam READ_DATA       = 4'd6;
    localparam DATA_ACK_WAIT   = 4'd7;
    localparam STOP            = 4'd8;
    localparam DONE            = 4'd9;

    reg [3:0] state, next_state;
    reg [7:0] data_reg;
    reg [6:0] slave_addr_reg;
    reg [2:0] bit_counter;
    reg ack_received;
    reg sda_drive;
    reg sda_data;
    reg rw_bit;

    reg [9:0] scl_counter;
    reg scl_prev;
    wire scl_rise, scl_fall;

    // SCL clock divider
    always @(posedge clk or posedge rst) begin
        if (rst) begin
            scl_counter <= 10'd0;
            scl         <= 1'b1;
        end else if (scl_counter == 10'd9) begin
            scl_counter <= 10'd0;
            scl         <= ~scl;
        end else begin
            scl_counter <= scl_counter + 10'd1;
        end
    end

    // Edge detection for SCL, synchronous to clk
    always @(posedge clk or posedge rst) begin
        if (rst) scl_prev <= 1'b1;
        else     scl_prev <= scl;
    end
    assign scl_rise = (scl == 1'b1) && (scl_prev == 1'b0);
    assign scl_fall = (scl == 1'b0) && (scl_prev == 1'b1);

    // SDA line (open-drain style)
    assign sda = (sda_drive) ? sda_data : 1'bz;

    // Sequential state + datapath update
    always @(posedge clk or posedge rst) begin
        if (rst) begin
            state          <= IDLE;
            slave_addr_reg <= slave_addr;
            data_reg       <= data;
            bit_counter    <= 3'd6;
            ack_received   <= 1'b0;
            sda_data       <= 1'b1;
            sda_drive      <= 1'b0;
            rw_bit         <= 1'b0;
        end else begin
            state <= next_state;

            case (state)
                IDLE: begin
                    sda_drive <= 1'b1;
                    sda_data  <= 1'b1; // idle bus high
                    rw_bit    <= 1'b0; // 0 = write
                end

                START: begin
                    sda_drive   <= 1'b1;
                    sda_data    <= 1'b0; // pull SDA low to start
                    bit_counter <= 3'd6;
                end

                SEND_SLAVE_ADDR: begin
                    sda_drive <= 1'b1;
                    sda_data  <= slave_addr_reg[bit_counter];
                    if (scl_fall && bit_counter != 0)
                        bit_counter <= bit_counter - 1'b1;
                end

                ACK_WAIT: begin
                    sda_drive <= 1'b0; // release SDA, let slave drive ACK
                    if (scl_rise)
                        ack_received <= (sda == 1'b0);
                end

                SEND_RW_BIT: begin
                    sda_drive   <= 1'b1;
                    sda_data    <= rw_bit;
                    bit_counter <= 3'd7; // get ready for data byte
                end

                SEND_DATA: begin
                    sda_drive <= 1'b1;
                    sda_data  <= data_reg[bit_counter];
                    if (scl_fall && bit_counter != 0)
                        bit_counter <= bit_counter - 1'b1;
                end

                READ_DATA: begin
                    sda_drive <= 1'b0;
                    if (scl_rise) begin
                        data_reg[bit_counter] <= sda;
                        if (bit_counter != 0)
                            bit_counter <= bit_counter - 1'b1;
                    end
                end

                DATA_ACK_WAIT: begin
                    sda_drive <= 1'b0;
                    if (scl_rise)
                        ack_received <= (sda == 1'b0);
                end

                STOP: begin
                    sda_drive <= 1'b1;
                    if (scl == 1'b0)
                        sda_data <= 1'b0; // ensure low while clock low
                    else
                        sda_data <= 1'b1; // rise while clock high = STOP
                end

                DONE: begin
                    sda_drive <= 1'b0;
                end

                default: ;
            endcase
        end
    end

    // Next-state (combinational, no register writes here)
    always @(*) begin
        next_state = state;
        case (state)
            IDLE:            next_state = START;
            START:           next_state = SEND_SLAVE_ADDR;

            SEND_SLAVE_ADDR:
                if (scl_fall && bit_counter == 0)
                    next_state = ACK_WAIT;

            ACK_WAIT:
                if (scl_fall)
                    next_state = ack_received ? SEND_RW_BIT : STOP;

            SEND_RW_BIT:
                if (scl_fall)
                    next_state = rw_bit ? READ_DATA : SEND_DATA;

            SEND_DATA:
                if (scl_fall && bit_counter == 0)
                    next_state = DATA_ACK_WAIT;

            READ_DATA:
                if (scl_rise && bit_counter == 0)
                    next_state = DATA_ACK_WAIT;

            DATA_ACK_WAIT:
                if (scl_fall)
                    next_state = STOP;

            STOP:
                if (scl_rise)
                    next_state = DONE;

            DONE:            next_state = DONE; // change to IDLE if you want it to repeat

            default:         next_state = IDLE;
        endcase
    end

endmodule