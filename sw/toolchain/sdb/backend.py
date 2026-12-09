from abc import ABC, abstractmethod

class SdbTarget(ABC):
    """Единый контракт отладчика sdb (Setun Debugger) для Sim, RTL и FPGA."""
    name: str = "abstract"

    @abstractmethod
    def load_image(self, mem: dict[int, int]) -> None: ...

    @abstractmethod
    def reset(self) -> None: ...

    @abstractmethod
    def step(self, count: int = 1) -> str:
        """Возвращает причину останова: 'step', 'halt', 'breakpoint'."""
        ...

    @abstractmethod
    def toggle_breakpoint(self, addr: int, slot: int = 0) -> bool: ...

    @abstractmethod
    def get_breakpoints(self) -> list[tuple[int, int]]: ...

    @abstractmethod
    def read_regs(self) -> list[int]: ...

    @abstractmethod
    def write_reg(self, idx: int, val: int) -> None: ...

    @abstractmethod
    def read_mem(self, start_addr: int, count: int) -> dict[int, int]: ...

    @abstractmethod
    def write_mem(self, addr: int, word: int) -> None: ...

    @abstractmethod
    def send_uart_rx(self, text: str) -> None: ...

    @abstractmethod
    def get_state_dict(self) -> dict: ...
