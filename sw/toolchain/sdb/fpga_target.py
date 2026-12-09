from .sim_target import SimTarget

class FpgaUartTarget(SimTarget):
    """Заготовка аппаратного бэкенда для платы PZ-A7100-KFB (/dev/ttyUSB0)."""
    name = "FPGA PZ-A7100-KFB (UART)"

    def __init__(self, port: str = "/dev/ttyUSB0", baud: int = 115200):
        super().__init__()
        self.port = port
        self.baud = baud
