# Запуск RV32I на Tang Nano 9K

Сборка рассчитана на Tang Nano 9K с `GW1NR-LV9QN88PC6/I5`, семейство
`GW1N-9C`. Верхний модуль `top` подключает SoC к генератору 27 МГц и держит
сброс первые 16 тактов после конфигурации. Обе кнопки остаются входами MMIO.

## Пины

Числа в `tangnano9k.cst` — номера выводов корпуса FPGA. Обозначения кнопок
S1 и S2 соответствуют исправленной маркировке платы в схеме rev 6202.

| Сигнал | Вывод FPGA | Подключение |
|---|---:|---|
| `clk_27m` | 52 | Генератор платы |
| `uart_tx_pin`, `uart_rx_pin` | 17, 18 | Встроенный USB-UART BL702 |
| `buttons_n[0]`, `buttons_n[1]` | 4, 3 | S1 и S2, активный ноль, 1,8 В |
| `led_n[0]`–`led_n[5]` | 10, 11, 13, 14, 15, 16 | Светодиоды платы, активный ноль, 1,8 В |
| `pwm_pin` | 25 | J5, GPIO 3,3 В |
| `buzzer` | 26 | J5, управляющий вход транзисторного ключа, 3,3 В |

[Распиновка Sipeed](https://en.wiki.sipeed.com/hardware/en/tang/Tang-Nano-9K/Nano-9K.html#pinmap) ·
[Схема платы, лист с GPIO и BL702](https://uelectronics.com/wp-content/uploads/2024/11/Tang_Nano_9k_3672_Schematic.pdf)

## Сборка и проверка

```sh
make test-board
make fpga
```

Для симуляции нужен Icarus Verilog. Для битстрима нужны Yosys,
`nextpnr-himbaechel` с поддержкой Gowin и `gowin_pack` из Apicula.
Демонстрационная программа `asm/board.s` собирается ассемблером проекта
и загружается в память инструкций при синтезе. Готовый битстрим находится
в `build/top.fs`, отчёты — в `build/synth.log` и `build/pnr.log`.
[Документация Apicula для Tang Nano 9K](https://github.com/YosysHQ/apicula/blob/master/readme.md)

В аппаратной конфигурации 1 КиБ памяти данных размещается во встроенной BSRAM.
Инструкции чтения RAM занимают на один такт больше, а обращения к MMIO
по-прежнему выполняются за один такт.

## Проверка на плате

Подключите Tang Nano 9K по USB и выполните:

```sh
make program-fpga
```

Команда загружает битстрим в энергозависимую SRAM конфигурации FPGA.
Встроенный светодиод LED1 должен переключаться примерно каждые полсекунды.
USB-UART должен периодически печатать `OK` в режиме 115200 8N1.
На PWM чередуются заполнения 25% и 75%. Осциллограф или внешний индикатор
нужен только для проверки этого внешнего вывода.
[Документация openFPGALoader](https://trabucayre.github.io/openFPGALoader/guide/first-steps.html)
