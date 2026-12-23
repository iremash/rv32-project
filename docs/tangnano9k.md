# Запуск RV32I на Tang Nano 9K

Сборка рассчитана на Tang Nano 9K с `GW1NR-LV9QN88PC6/I5`, семейство
`GW1N-9C`. Верхний модуль `top` подключает SoC к генератору 27 МГц и держит
сброс первые 16 тактов после конфигурации. Обе кнопки остаются входами MMIO.

## Пины

Числа в [src/tangnano9k.cst](../src/tangnano9k.cst) — номера выводов корпуса FPGA. Обозначения кнопок
S1 и S2 соответствуют исправленной маркировке платы в схеме rev 6202.

| Сигнал | Вывод FPGA | Подключение |
|---|---:|---|
| `clk_27m` | 52 | Генератор платы |
| `uart_tx_pin`, `uart_rx_pin` | 17, 18 | Встроенный USB-UART BL702 |
| `buttons_n[0]`, `buttons_n[1]` | 4, 3 | S1 и S2, активный ноль, 1,8 В |
| `led_n[0]`–`led_n[5]` | 10, 11, 13, 14, 15, 16 | Светодиоды платы, активный ноль, 1,8 В |
| `pwm_pin` | 25 | J5, GPIO 3,3 В |
| `buzzer` | 26 | J5, управляющий вход транзисторного ключа, 3,3 В |
| `mic_clk`, `mic_data` | 27, 28 | J5, PDM к микрофону и обратно, 3,3 В на стороне FPGA |

[Распиновка Sipeed](https://en.wiki.sipeed.com/hardware/en/tang/Tang-Nano-9K/Nano-9K.html#pinmap) ·
[Схема платы, лист с GPIO и BL702](https://uelectronics.com/wp-content/uploads/2024/11/Tang_Nano_9k_3672_Schematic.pdf)

## Сборка и проверка

Команды выполняются из корня проекта. Для тестов нужны Make, компилятор C11
и Icarus Verilog. Для сборки под FPGA понадобятся Yosys,
`nextpnr-himbaechel` с поддержкой Gowin и `gowin_pack` из Apicula.

`make test-board` проверяет запуск платы в симуляции и выполнение инструкций
RV32I с синхронной памятью данных. В выводе должны быть `PASS board startup`
и `PASS`.

На плате 1 КиБ памяти данных размещён во встроенной BSRAM.
Чтение из неё занимает два такта, обращение к MMIO — один.

| Команда | Прошивка | Файл для загрузки |
|---|---|---|
| `make fpga` | [Проверка светодиода, UART и ШИМ](../src/asm/board.s) | `build/top.fs` |
| `make fpga-alarm` | [Будильник с PDM-микрофоном](../src/asm/alarm.s) | `build/alarm.fs` |

По умолчанию будильник выключен. Для демо время задаётся до сборки
[в прошивке будильника](../README.md#запуск).

Отчёты синтеза и трассировки лежат в `build/`. Для проверки платы это
`synth.log` и `pnr.log`, для будильника — `alarm-synth.log` и `alarm-pnr.log`.
[Документация Apicula](https://github.com/YosysHQ/apicula/blob/master/readme.md)

## Загрузка из Windows

Команды выполняются в PowerShell из корня проекта. С ключом `--detect`
openFPGALoader ищет подключённую по USB плату. Вторая команда загружает
диагностическую прошивку.

```powershell
openFPGALoader.exe -b tangnano9k --detect
openFPGALoader.exe -b tangnano9k .\build\top.fs
```

Светодиод LED1 переключается каждые полсекунды. С тем же интервалом
в терминале на COM-порту платы появляется `OK`. Настройки порта — 115200 бод,
8N1. На выводе 25 коэффициент заполнения ШИМ чередуется между 25% и 75%.

Для запуска будильника вместо `top.fs` загружается `alarm.fs`.

```powershell
openFPGALoader.exe -b tangnano9k .\build\alarm.fs
```

Оба варианта прошивки хранятся в SRAM до отключения питания.

[Документация openFPGALoader](https://trabucayre.github.io/openFPGALoader/guide/first-steps.html)
