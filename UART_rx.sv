module UART_rx (


    input logic clk,
    input logic rst_n,
    output logic [7:0] rx_data,
    input logic RX,
    input logic clr_rdy,
    output logic rdy
);

    logic start, receiving, set_rdy, shift;
    logic [3:0] bit_cnt; // 4 bits to count up to 10 (1 start, 8 data, 1 stop)
    logic [12:0] baud_cnt; // 13 bits to count down from 5208 (50MHz clock)


    /** start with state machine
    Inputs: clk, rst_n, bit_cnt
    Outputs: receiving, start, set_rdy
    **/

    // only 2 states needed
    typedef enum logic [1:0] {IDLE,ACTIVE} state_t;

    state_t current_state, next_state;

    // flop to store SM state
    always_ff @(posedge clk or negedge rst_n) begin
        if(!rst_n)
            current_state <= IDLE; // reset to idle state
        else
            current_state <= next_state; // move to next state
    end


    // double flop to handle metastability on RX input
    logic RX_sync_0, RX_sync_1;
    always_ff @(posedge clk or negedge rst_n) begin
        if(!rst_n) begin
            RX_sync_0 <= {9{1'b1}};; // idle state is high
            RX_sync_1 <= {9{1'b1}};; // idle state is high
        end
        else begin
            RX_sync_0 <= RX; // first flop
            RX_sync_1 <= RX_sync_0; // second flop
        end
    end


    // watch out only 3 states so we absorb the unused state into the default case OR wildcard?
    always_comb begin

        next_state = IDLE; // default to reset i.e. IDLE
        start = 1'b0; // default outputs to 0
        receiving = 1'b0;
        set_rdy = 1'b0;

        case(current_state)

            // when seeing the start of the first low/0 bit, we want to count off half a baud period so that we're reading in the middle of each bit
            // after that though we load it with the full baud period
            IDLE: if(RX_sync_1==0) begin
                // asert start and transition to ACTIVE state
                start = 1'b1; // assert load to load all
                next_state = ACTIVE; // go to active state and start receiving
            end

            ACTIVE: begin
                // 2 scenarios, bit_cnt<10 i.e. we are NOT ready, or bit_cnt==10 i.e. data READY
                if(bit_cnt < 4'b1010) begin
                    receiving = 1'b1; // we are still transmitting
                    next_state = ACTIVE; // stay in ACTIVE state
                end
                else begin
                    set_rdy = 1'b1; // we are done receiving
                    next_state = IDLE; // go back to idle state
                end
            end

        endcase
    end

    // S-R flop for rdy
    always_ff @(posedge clk or negedge rst_n) begin
        if(!rst_n)
            rdy <= 1'b0; // reset to 0
        else begin
            if(set_rdy)
                rdy <= 1'b1; // assert rdy when set_rdy is asserted
            else if(start|clr_rdy)
                rdy <= 1'b0; // knock it down to 0 when start is asserted (new receive)
            // implicit hold state
        end
    end


    // count DOWN from 5208 to 0, and it loads either 5208 or 2604, depending on if it's the start bit or not
    // baud counter logic
    always_ff @(posedge clk) begin
        if(start|shift) begin
            if(start) begin
                baud_cnt <= 13'd2604; // reset to 2604 if loading the start bit
            end
            else begin
                baud_cnt <= 13'd5208; // reset to 5208 if loading any other bit
            end
        end
        else if(receiving)
                baud_cnt <= baud_cnt - 1'b1; // decrement by 1
        // not receiving, implicit hold value
    end

    // assert shift when baud counter runs out
    logic baud_flag;
    assign baud_flag = (baud_cnt == 0) ? 1'b1 : 1'b0;
    assign shift = (baud_flag) ? 1'b1 : 1'b0;

    // bit_cnt logic SAME
    always_ff @(posedge clk) begin
        if(start)
            bit_cnt <= 4'h0; // reset to 0 when load is asserted
        else if(shift) // only increment when we are shifting
            bit_cnt <= bit_cnt + 1; // increment by 1
        // implied holding state here
    end


    //TODO: complete shift register stuff
    logic [8:0] rx_shft_reg;

    // always_ff block for shift register that's 9 bits wise (1 start bit, 8 data bits followed by a 1)
    // Has 2 modes: shift in data from RX, or hold

    always_ff @(posedge clk or negedge rst_n) begin
        if(!rst_n)
            rx_shft_reg <= {9{1'b1}}; // idle state is high
        else begin
            if(shift)
                rx_shft_reg <= {RX_sync_1,rx_shft_reg[8:1]}; // shift in the RX data, LSB first
            // implied hold state here
        end
    end

    assign rx_data = rx_shft_reg[7:0];

// for testing: tx_done is asserted half a baud after rx_done or rdy or whatever, so when
//transmitting a 2nd byte make sure to wait for tx_done and not go based off of rdy, thats a mistake


endmodule