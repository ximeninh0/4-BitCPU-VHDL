LIBRARY ieee;
USE ieee.std_logic_1164.all;
use work.CPU_PACKAGE.all;

ENTITY UC_CPU IS 
port(
	OPCODE : IN STD_LOGIC_VECTOR(7 DOWNTO 0); -- Function, envia os 4 MSB para a ULA e utiliza o restante para manusear os registradores
	Clock : in std_logic;							-- Clock que dita a velocidade da troca de estados
	RESET : IN STD_LOGIC;							-- RESET para retornar para o estado inicial
	En : IN STD_LOGIC;								-- Sinal para confirmar a operação desejada
   R_in : OUT STD_LOGIC_VECTOR(1 TO 3);		-- Sinais para controlar entrada de dados nos registradores de propósito geral
   R_out : OUT STD_LOGIC_VECTOR(1 TO 3);		-- Sinais para controlar saída de dados nos registradores de propósito geral
	G_in : OUT STD_LOGIC;							-- Sinais para controlar entrada e saída de dados nos registradores de propósito específico
	G_out : OUT STD_LOGIC;
	A_in : OUT STD_LOGIC;
	B_in : OUT STD_LOGIC;
   DONE : OUT STD_LOGIC;							-- Pisca quando termina a operação
   EXTERN : OUT STD_LOGIC;							-- Permite a entrada de DATA no barramento
   OP_ULA: OUT STD_LOGIC_VECTOR (3 DOWNTO 0)	-- Operação que vai para a ULA
	);
END UC_CPU;

ARCHITECTURE Behavior OF UC_CPU IS

TYPE state_type IS (IDLE,LOADOUT_R1G,LOADOUT_R2G,LOADOUT_R3G,		-- Definição dos Estados
LOADOUT_R1A,LOADOUT_R2A,LOADOUT_R3A,
LOADOUT_GR1,LOADOUT_GR2,LOADOUT_GR3,
SECOND_READ,RESULT,
EXTERN_LOAD,
R1_RECEBE_R3,R3_RECEBE_R2,R2_RECEBE_R1
); 
							
SIGNAL ESTADO : State_type := IDLE; -- Sinal estado (começa em IDLE)

-- Sinais auxiliares
SIGNAL OPERATION,REG_DATA : STD_LOGIC_VECTOR(3 DOWNTO 0);
SIGNAL DECODER_EN,DATA_DECOD_KEY: STD_LOGIC;
SIGNAL DECOD_KEY : STD_LOGIC_VECTOR(4 DOWNTO 0);
SIGNAL FLAG_COMPARE: STD_LOGIC;
BEGIN

-- Separação do OPCODE do resto do function
OPERATION <= OPCODE(7 DOWNTO 4);
OP_ULA <= OPERATION;

-- Sinal que detecta operação de SWAP
DECODER_EN <= OPERATION(0) AND OPERATION(1) AND OPERATION(2) AND OPERATION(3);

-- Sinal de entrada para o decoder do SWAP
DECOD_KEY <= DECODER_EN & OPCODE(3 DOWNTO 0);

-- Sinal que detecta operação de compare
FLAG_COMPARE <= OPERATION(0) AND OPERATION(1) AND OPERATION(2) AND NOT OPERATION(3);


-- Decoder que fará a unificação dos códigos de Rx | Ry no comando a fim de economizar a quantidade de estados para a operação de SWAP
	WITH DECOD_KEY SELECT
	 REG_DATA <= "1001" when "10110",
					 "0111" when "11101",
					 "1110" when "11011",
					 OPCODE(3 DOWNTO 0) when others;
					 



PROCESS (clock,En)
BEGIN
	IF RESET = '1' THEN
		ESTADO<= IDLE;
		-- SINAL RESET PARA REINICAR UC
	ELSIF (clock'EVENT AND clock = '1') THEN

	CASE ESTADO IS
	
		-- ESTADO IDLE: É o estado inicial responsável por fazer o tratamento do LOAD e leitura de Rx
		WHEN IDLE=>
			IF (REG_DATA(3 DOWNTO 2) = "01") AND (En = '1') THEN
				ESTADO <= LOADOUT_R1A;
				
			ELSIF (REG_DATA(3 DOWNTO 2) = "10") AND (En = '1') THEN
				ESTADO <= LOADOUT_R2A;
				
			ELSIF (REG_DATA(3 DOWNTO 2)) = "11" AND (En = '1') THEN
				ESTADO <= LOADOUT_R3A;
				
			ELSIF (OPCODE(7 DOWNTO 4) = "1000") AND (En = '1') THEN
				ESTADO <= EXTERN_LOAD;

			ELSE
				ESTADO <= IDLE;
			END IF;	

		-- Estados que acionam o resultado da ULA, mandando o valor de Ry para B
		WHEN LOADOUT_R1G=>
			ESTADO<= RESULT;
			
		WHEN LOADOUT_R2G=>
			ESTADO<= RESULT;

		WHEN LOADOUT_R3G=>
			ESTADO<= RESULT;

		-- Estados que guardam o sinal de Rx em A
		WHEN LOADOUT_R1A=>
			ESTADO<= SECOND_READ;
			
		WHEN LOADOUT_R2A=>
			ESTADO<= SECOND_READ;
			
		WHEN LOADOUT_R3A=>
			ESTADO<= SECOND_READ;
			
		-- Estado que guarda o resultado da operação da ULA em Rx 
		WHEN LOADOUT_GR1=>
			ESTADO<=IDLE;
			
		WHEN LOADOUT_GR2=>
			ESTADO<=IDLE;
			
		WHEN LOADOUT_GR3=>
			ESTADO<=IDLE;

		-- Estado com decoder que faz o LOAD do valor de DATA
		WHEN EXTERN_LOAD=>
			ESTADO<= IDLE;
			
			
		-- Estado que vai fazer a leitura da segunda parte do OPCODE do 
		WHEN SECOND_READ=>
			IF (REG_DATA(1 DOWNTO 0) = "01") THEN
				ESTADO <= LOADOUT_R1G;
				
			ELSIF (REG_DATA(1 DOWNTO 0) = "10") THEN
				ESTADO <= LOADOUT_R2G;
				
			ELSIF (REG_DATA(1 DOWNTO 0) = "11") THEN
				ESTADO <= LOADOUT_R3G;
			ELSE
				ESTADO <= SECOND_READ;
			END IF;	
			
		-- Estado que Recebe o resultado da ULA em G
		WHEN RESULT=>
			IF (REG_DATA(3 DOWNTO 2) = "01") AND (DECODER_EN = '0') AND (FLAG_COMPARE ='0') AND (En ='0') THEN
				ESTADO <= LOADOUT_GR1;
				
			ELSIF (REG_DATA(3 DOWNTO 2) = "10") AND (DECODER_EN = '0') AND (FLAG_COMPARE ='0') AND (En ='0')  THEN
				ESTADO <= LOADOUT_GR2;
				
			ELSIF (REG_DATA(3 DOWNTO 2) = "11") AND (DECODER_EN = '0') AND (FLAG_COMPARE ='0') AND (En ='0') THEN
				ESTADO <= LOADOUT_GR3;

			-- Dependendo do Código RxRy, faz o SWAP com base no código dos registradores
			ELSIF (REG_DATA = "1001") AND DECODER_EN = '1' AND (En ='0') THEN
				ESTADO <= R2_RECEBE_R1;
				
			ELSIF (REG_DATA = "1110") AND DECODER_EN = '1' AND (En ='0') THEN
				ESTADO <= R3_RECEBE_R2;
				
			ELSIF (REG_DATA = "0111") AND DECODER_EN = '1' AND (En ='0') THEN
				ESTADO <= R1_RECEBE_R3;
			
			-- Se detectada comparação, vai direto para IDLE
			ELSIF FLAG_COMPARE = '1' AND (En ='0') THEN
				ESTADO<= IDLE;
			ELSE
				ESTADO <= RESULT;
			END IF;	
			

			
		-- R2 recebe o conteúdo de R1
		WHEN R2_RECEBE_R1=>
			ESTADO<= LOADOUT_GR1;

		-- R3 recebe o conteúdo de R2
		WHEN R3_RECEBE_R2=>
			ESTADO<= LOADOUT_GR2;
			
		-- R1 recebe o conteúdo de R3	
		WHEN R1_RECEBE_R3=>
			ESTADO<= LOADOUT_GR3;
			
		WHEN OTHERS =>
		R_in(1 TO 3) <= "000";
		R_out(1 TO 3) <= "000";
		A_in <= '0';
		G_in <= '0';
		G_out <= '0';
		DONE<= '0';
		Extern <= '0';		
		END CASE;
	END IF;
END PROCESS;


-- Case dedicado à manipulação dos sinais de cada estado
PROCESS (ESTADO,RESET)
BEGIN
	CASE ESTADO IS
		-- Aguarda instrução Rd Rs
		WHEN IDLE=>
		R_in(1 TO 3) <= "000";
		R_out(1 TO 3) <= "000";
		A_in <= '0';
		B_in <= '0';

		G_in <= '0';
		G_out <= '0';
		Extern <= '0';
		DONE<= '0';
		
		-- B <- R1
		WHEN LOADOUT_R1G=>
		R_out(1) <= '1';
		R_out(2) <= '0';
		R_out(3) <= '0';
		R_in <= "000";
		
		B_in <= '1';
		G_out <= '0';
		G_in <= '0';
		A_in <='0';
		DONE<= '1';

		-- B <- R2
		WHEN LOADOUT_R2G=>
		R_out(1) <= '0';
		R_out(2) <= '1';
		R_out(3) <= '0';
		R_in <= "000";
		
		B_in <= '1';
		G_out <= '0';
		G_in <= '0';
		A_in <='0';
		DONE<= '1';

		-- B <- R3
		WHEN LOADOUT_R3G=>
		R_out(1) <= '0';
		R_out(2) <= '0';
		R_out(3) <= '1';
		R_in <= "000";
		
		B_in <= '1';
		G_out <= '0';
		G_in <= '0';
		A_in <='0';
		DONE<= '1';

		-- A <- R1
		WHEN LOADOUT_R1A=>
		R_out(1) <= '1';
		R_out(2) <= '0';
		R_out(3) <= '0';
		R_in <= "000";
		B_in <= '0';

		G_out <= '0';
		G_in <= '0';
		A_in <='1';
		DONE<= '0';
		
		-- A <- R2
		WHEN LOADOUT_R2A=>
		R_out(1) <= '0';
		R_out(2) <= '1';
		R_out(3) <= '0';
		R_in <= "000";
		B_in <= '0';

		G_out <= '0';
		G_in <= '0';
		A_in <='1';
		DONE<= '0';

		-- A <- R3
		WHEN LOADOUT_R3A=>
		R_out(1) <= '0';
		R_out(2) <= '0';
		R_out(3) <= '1';
		R_in <= "000";
		B_in <= '0';

		G_out <= '0';
		G_in <= '0';
		A_in <='1';
		DONE<= '0';

		-- R1 <- G
		WHEN LOADOUT_GR1=>
		R_in(1) <= '1';
		R_in(2) <= '0';
		R_in(3) <= '0';
		R_out <= "000";
		B_in <= '0';

		G_out <= '1';
		G_in <= '0';
		A_in <='0';
		DONE<= '0';

		-- R2 <- G
		WHEN LOADOUT_GR2=>
		R_in(1) <= '0';
		R_in(2) <= '1';
		R_in(3) <= '0';
		R_out <= "000";
		B_in <= '0';

		G_out <= '1';
		G_in <= '0';
		A_in <='0';
		DONE<= '0';

		-- R3 <- G
		WHEN LOADOUT_GR3=>
		R_in(1) <= '0';
		R_in(2) <= '0';
		R_in(3) <= '1';
		R_out <= "000";
		B_in <= '0';

		G_out <= '1';
		G_in <= '0';
		A_in <='0';
		DONE<= '0';

		-- Decoder do LOAD (ainda acho mais aconselhável a utilização de sinais paralelos)
		WHEN EXTERN_LOAD=>
		IF REG_DATA(1 DOWNTO 0) = "01"  THEN
			R_in(1) <= '1';
			Extern <= '1';
			DONE<= '1';
			B_in <= '0';

		ELSIF REG_DATA(1 DOWNTO 0) = "10"  THEN
			R_in(2) <= '1';
			Extern <= '1';
			DONE<= '1';
			B_in <= '0';

		ELSIF REG_DATA(1 DOWNTO 0) = "11"  THEN
			R_in(3) <= '1';
			Extern <= '1';
			DONE<= '1';
			B_in <= '0';

		ELSE
			R_in<= "000";
			R_out <= "000";
			G_out <= '0';
			B_in <= '0';

			extern<='0';
			G_in <= '0';
			A_in <='0';
			DONE<= '0';
		END IF;

		-- Lê a segunda parte da instrução que refere á Rs (Ry)
		WHEN SECOND_READ=>
		R_in(1 TO 3) <= "000";
		R_out(1 TO 3) <= "000";
		
		B_in <= '0';
		A_in <= '0';
		G_in <= '0';
		G_out <= '0';
		DONE <= '0';
		Extern <= '0';

		-- G <- ULA
		WHEN RESULT=>
		R_in(1 TO 3) <= "000";
		R_out(1 TO 3) <= "000";
		A_in <= '0';
		B_in <= '0';

		G_in <= '1';
		G_out <= '0';
		DONE<= '0';
		Extern <= '0';
		
		-- R2 <- R1
		WHEN R2_RECEBE_R1=>
		R_in(1 TO 3) <= "010";
		R_out(1 TO 3) <= "100";
		A_in <= '0';
		B_in <= '0';
		G_in <= '0';
		G_out <= '0';
		DONE<= '0';
		
		-- R3 <- R2
		WHEN R3_RECEBE_R2=>
		R_in(1 TO 3) <= "001";
		R_out(1 TO 3) <= "010";
		A_in <= '0';
		B_in <= '0';
		G_in <= '0';
		G_out <= '0';
		DONE<= '0';

		-- R1 <- R3
		WHEN R1_RECEBE_R3=>
		R_in(1 TO 3) <= "100";
		R_out(1 TO 3) <= "001";
		A_in <= '0';
		B_in <= '0';
		G_in <= '0';
		G_out <= '0';
		DONE<= '0';

		WHEN OTHERS =>
		R_in(1 TO 3) <= "000";
		R_out(1 TO 3) <= "000";
		A_in <= '0';
		B_in <= '0';
		G_in <= '0';
		G_out <= '0';
		DONE<= '0';
		Extern <= '0';
			END CASE;
END PROCESS;

END Behavior;