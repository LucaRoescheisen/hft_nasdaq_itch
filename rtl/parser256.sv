module parser256(
  input clk,
  input reset,
  input [255:0] bus,
  input rx_sof,
  input rx_eof,
  input [31:0] rx_keep,
  input rx_valid,
 

  output logic [2:0] messages_processed

  );
  parameter int ASM_LINE_LEN = 1024;



  logic [255:0]block_1;
  logic [255:0]block_2;
  logic [255:0]block_3;
  logic [8:0]block_1_leftover;
  logic [8:0]block_2_leftover;
  logic [8:0]block_3_leftover;
  logic [8:0]block_1_shifted;
  logic [8:0]block_2_shifted;
  logic [8:0]block_3_shifted;
  logic [8:0]block_1_leftover_w;
  logic [8:0]block_2_leftover_w;
  logic [8:0]block_3_leftover_w;
  logic [2:0] block_free;
  logic [2:0] block_queue [2:0];
  logic [1:0] queue_ptr;
  logic [1:0] front_ptr;

  logic rx_sof_reg;
  logic [15:0] first_msg_len;
  logic [15:0] first_msg_len_reg;




  // ALways block 1 -> block 2 -> block 3 -> block 1 ....
  logic [8:0] msg_len;
  logic [255:0] ones;
  logic [255:0]underflow_ones;

  logic msg_len_leak; //TODO implement a system that if msglen leaks to next frame we need to pipe it differently
  logic msg_len_leak_r;
  logic overflow;

logic [9:0] total_span;
logic ovf_2;
logic ovf_3;
logic [9:0] pre;

logic [9:0] shifted;

  always_comb begin
    block_1_leftover_w = 256;
    case(block_active) 
      2'b001: begin
        pre = 256 - block_1_shifted[8:0];
        if((pre) < 16) begin
          msg_len = {block_1[7:0], 1'b0};
          msg_len_leak = 1;
        end
        else begin
          msg_len = (block_1_leftover == 0) ? 0 : {block_1[7], block_1[15:8]} <<3;
          total_span = msg_len + block_1_shifted[8:0];
          ovf_2 = (total_span > 10'd256);
          block_2_leftover_w = ovf_2 ? 9'(total_span - 10'd256) : 9'd0;
          ovf_3 = (total_span > 10'd512);
          block_3_leftover_w = ovf_3 ? 9'(total_span - 10'd512) : 9'd0;


          shifted = msg_len - block_2_leftover - block_3_leftover;


        end
      end
      2'b010: begin
        pre = 256 - block_2_shifted[8:0];
        if((pre) < 16) begin
          msg_len = {block_2[7:0], 1'b0};
          msg_len_leak = 1;
        end
        else begin 
          msg_len = (block_2_leftover == 0) ? 0 : {block_1[7], block_1[15:8]} <<3;
          total_span = msg_len + block_2_shifted[8:0];
          ovf_2 = (total_span > 10'd256);
          block_3_leftover_w = ovf_2 ? 9'(total_span - 10'd256) : 9'd0;
          ovf_3 = (total_span > 10'd512);
          block_1_leftover_w = ovf_3 ? 9'(total_span - 10'd512) : 9'd0;
        end
      end
      2'b011: begin
        pre = 256 - block_3_shifted[8:0];
        if((pre) < 16) begin
          msg_len = {block_3[7:0], 1'b0};
          msg_len_leak = 1;
        end
        else begin 
          msg_len = (block_1_leftover == 0) ? 0 : {block_1[7], block_1[15:8]} <<3;
          total_span = msg_len + block_3_shifted[8:0];
          ovf_2 = (total_span > 10'd256);
          block_1_leftover_w = ovf_2 ? 9'(total_span - 10'd256) : 9'd0;
          ovf_3 = (total_span > 10'd512);
          block_2_leftover_w = ovf_3 ? 9'(total_span - 10'd512) : 9'd0;


        end

  
      end
        default : msg_len = 0;
    endcase
    
    overflow = ovf_2; 
    
    ones = ~({256{1'b1}} << msg_len[8:0]);
    underflow_ones = ~({256{1'b1}} << (pre[8:0]));
  end

  logic [319:0] extracted_message;
  logic bit_test;
  logic [1:0] block_active;
//Insert into asm line
  always_ff @(posedge clk) begin
    if(reset) begin
      block_1 <= 0;
      block_2 <= 0;
      block_3 <= 0;
      queue_ptr <= 0;
      rx_sof_reg <=0;
      front_ptr <= 1;
      extracted_message <= 0;
      msg_len_leak_r <= 0;
bit_test <= 0;
  block_1_leftover <=256;
   block_2_leftover <= 256;
   block_3_leftover <= 256;
   block_1_shifted <= 0;
   block_2_shifted <= 0;
   block_3_shifted <= 0;

   block_free <= 3'b001;
   block_active <= 1;
    end 
    else begin 
      msg_len_leak_r <= msg_len_leak;
      block_1_leftover <= block_1_leftover_w;
      block_2_leftover <= block_2_leftover_w;
      block_3_leftover <= block_3_leftover_w;



      rx_sof_reg <= rx_sof;
      first_msg_len_reg <= first_msg_len;
      if(rx_valid) begin
        if(block_free == 3'b001) begin
          block_1 <= bus;
          block_free <= 3'b010;
          block_1_shifted <= 0;
          
        end  
        if(block_free == 3'b010) begin
          block_2 <= bus;
          block_2_shifted <= 0;
          block_free <= 3'b100;
        end       
        if(block_free == 3'b100) begin
          block_3 <= bus;
          block_free <= 3'b001;
          block_3_shifted <= 0;
        end
      end



      if(!overflow) begin
        case(block_active) 
          2'b01: begin 
            extracted_message <= 320'(block_1 & ones);
            //block_1 <= block_1 << ones;
            block_1_shifted <= block_1_shifted + msg_len;
            messages_processed <= extracted_message[2:0];
          end
          2'b10: begin
            extracted_message <= 320'(block_2 & ones);;
            //block_2 <= block_2 << ones;
            block_2_shifted <= block_2_shifted + msg_len;
          messages_processed <= extracted_message[2:0];
          end

          2'b11: begin
            extracted_message <= 320'(block_3 & ones);
            //block_3 <= block_3 << ones;
            block_3_shifted <= block_3_shifted + msg_len;
          messages_processed <= extracted_message[2:0];

          end
          default: extracted_message <= 0;
        endcase
      block_queue[front_ptr] <= 0;
      front_ptr <= front_ptr + 1;

      end
      else if(overflow) begin
        case(block_active) 
          2'b01: begin 
            if(bit_test) begin
              extracted_message <= extracted_message | 320'((block_2) << {shifted[9:3], 3'b000});
              bit_test <= 0;
            block_active <= block_active + 1;
            end
            else begin
            extracted_message <= 320'(block_1 & underflow_ones);
            messages_processed <= extracted_message[2:0];
            bit_test <= 1;
          end
        end
        2'b10: begin 
          extracted_message <= 320'(block_2 & underflow_ones);
          messages_processed <= extracted_message[2:0];
        end
        2'b11: begin
          extracted_message <= 320'(block_3 & underflow_ones);
          messages_processed <= extracted_message[2:0];
        end
          default: extracted_message <= 0;
        endcase
      end
      else begin
        block_1_shifted <= block_1_shifted;
        block_2_shifted <= block_2_shifted;
        block_3_shifted <= block_3_shifted;

      end
    end


  end

  endmodule
