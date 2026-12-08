# Лабораторная работа №2
### Расширение скриптов на BASH: работа с оборудованием и модулями ядра

**Студент:** Джунгуров Давид Владимирович  
**Группа:** К3121  


---

## Цель работы
Получить практические навыки написания скриптов на Bash (управляющие конструкции, циклы, функции, вычисления), научиться работать с утилитами инвентаризации оборудования (lscpu, lspci, dmidecode), а также освоить управление модулями ядра Linux (просмотр, загрузка с зависимостями, выгрузка и блокировка автозагрузки).

---

## Ход работы

### Часть 1. Настройка приглашения ввода и алиасов

1. В конфигурационном файле `~/.bashrc` настроил переменную `$PS1`, чтобы отображались время, имя пользователя, текущий каталог и знак `$`.
2. Создал алиас `hi`, который выводит приветствие с именем текущего пользователя. Для подстановки имени использована команда `whoami` внутри `$( )`. Внешние кавычки сделаны одинарными, чтобы `whoami` вызывался динамически при каждом запуске алиаса, а не раскрывался статически в момент чтения файла конфигурации.
3. Изменения применил командой `source ~/.bashrc`.

Строки из `~/.bashrc`:
```bash
PS1='\t \u \w$ '
alias hi='echo "Have a nice day, $(whoami)!"'
```

Пример работы в терминале:
```text
20:41:45 root ~# hi
Have a nice day, root!
```

---

### Часть 2. Простые скрипты на Bash

#### script221 — Сравнение двух строк
Скрипт принимает два аргумента и выводит сообщение об их равенстве или неравенстве. Предусмотрена проверка на количество аргументов.

```bash
#!/bin/bash

if [[ $# -ne 2 ]]; then
    echo "Использование: $0 <строка1> <строка2>"
    exit 1
fi

if [[ "$1" == "$2" ]]; then
    echo "Строки равны"
else
    echo "Строки не равны"
fi
```

Примеры запуска:
```text
$ ./script221 hello hello
Строки равны
$ ./script221 hello world
Строки не равны
$ ./script221 hello
Использование: ./script221 <строка1> <строка2>
```

#### script222 — Поиск максимального из трех чисел
Скрипт принимает три целых числа и выводит наибольшее из них. Проверяется корректность передачи трех аргументов, сравнение выполнено через арифметическое выражение `(( ))`.

```bash
#!/bin/bash

if [[ $# -ne 3 ]]; then
    echo "Использование: $0 <число1> <число2> <число3>"
    exit 1
fi

if (( $1 >= $2 && $1 >= $3 )); then
    echo "Максимальное: $1"
elif (( $2 >= $1 && $2 >= $3 )); then
    echo "Максимальное: $2"
else
    echo "Максимальное: $3"
fi
```

Примеры запуска:
```text
$ ./script222 5 12 3
Максимальное: 12
$ ./script222 -10 -5 -20
Максимальное: -5
$ ./script222 7 7 2
Максимальное: 7
```

#### script223 — Конкатенация строк до ввода "q"
Считывает строки с клавиатуры в цикле `while` и объединяет их в одну строку. При вводе символа `q` цикл прерывается, и итоговая строка выводится на экран.

```bash
#!/bin/bash

str_out=""
echo "Введите строки (для выхода введите 'q'):"
while true; do
    read -r str_in
    if [[ "$str_in" != "q" ]]; then
        str_out+="$str_in"
    else
        break
    fi
done

echo "$str_out"
```

Пример работы:
```text
$ ./script223
Введите строки (для выхода введите 'q'):
first_
second_
third
q
first_second_third
```

#### script224 — Подсчет введенных чисел до первого четного
Считывает числа в цикле, пока пользователь не введет четное число. Счетчик инкрементируется на каждой итерации (само четное число также засчитывается).

```bash
#!/bin/bash

count_enter_num=0
echo "Вводите целые числа (скрипт остановится на чётном):"
while true; do
    read -r num_in
    ((count_enter_num++))
    if (( num_in % 2 == 0 )); then
        break
    fi
done

echo "Количество введённых чисел: $count_enter_num"
```

Пример работы:
```text
$ ./script224
Вводите целые числа (скрипт остановится на чётном):
1
3
5
8
Количество введённых чисел: 4
```

#### script225 — Текстовое меню
Создает меню из 4 пунктов с запуском nano, vi, links или выходом. Перед запуском меню скрипт проверяет, установлены ли указанные программы в системе. Меню построено на конструкции `select`.

```bash
#!/bin/bash

for prog in nano vi links; do
    if ! which "$prog" > /dev/null 2>&1; then
        echo "Ошибка: программа '$prog' не установлена. Установите её перед запуском."
        exit 1
    fi
done

PS3="Выберите пункт: "
options=("nano" "vi" "links" "Выход")

select opt in "${options[@]}"; do
    case "$opt" in
        "nano")   nano ;;
        "vi")     vi ;;
        "links")  links ;;
        "Выход")  echo "Выход из меню."; break ;;
        *)        echo "Неверный ввод, попробуйте снова." ;;
    esac
done
```

Пример работы:
```text
$ ./script225
1) nano
2) vi
3) links
4) Выход
Выберите пункт: 4
Выход из меню.
```

#### script226 — Вывод начала или конца файла
Скрипт эмулирует базовое поведение `head` и `tail`. Принимает три параметра: путь к файлу, ключ `h` (начало) или `t` (конец) и количество строк. Реализована обработка ошибок: проверка количества аргументов, существования файла и корректности ключа.

```bash
#!/bin/bash

if [[ $# -ne 3 ]]; then
    echo "Использование: $0 <файл> <h|t> <количество строк>"
    exit 1
fi

file="$1"
key="$2"
num="$3"

if [[ ! -f "$file" ]]; then
    echo "Ошибка: файл '$file' не существует или недоступен"
    exit 1
fi

case "$key" in
    [Hh])
        head -n "$num" "$file" 2>/dev/null ;;
    [Tt])
        tail -n "$num" "$file" 2>/dev/null ;;
    *)
        echo "Ошибка: ключ должен быть 'h' (начало) или 't' (конец)"
        exit 1 ;;
esac
```

Примеры запуска:
```text
$ ./script226 /etc/passwd h 2
root:x:0:0:root:/root:/bin/bash
daemon:x:1:1:daemon:/usr/sbin:/usr/sbin/nologin

$ ./script226 /etc/passwd x 2
Ошибка: ключ должен быть 'h' (начало) или 't' (конец)

$ ./script226 /missing_file h 2
Ошибка: файл '/missing_file' не существует или недоступен
```

---

### Часть 3. Скрипт расчёта производительности в FLOPS (`script23`)

Скрипт оценивает производительность CPU, выполняя 200 операций умножения нецелых чисел с точностью 10 знаков после запятой с помощью утилиты `bc`. Вычисления вынесены в отдельную функцию `compute_flops()`, время замеряется с помощью `date +%s%N` до и после вызова функции.

```bash
#!/bin/bash

ITERATIONS=200
NUMBER="3.1415926535"
PRECISION=10

compute_flops() {
    local i
    for (( i = 0; i < ITERATIONS; i++ )); do
        echo "scale=$PRECISION; $NUMBER * $NUMBER" | bc > /dev/null
    done
}

t_start=$(date +%s%N)
compute_flops
t_end=$(date +%s%N)

elapsed_ns=$(( t_end - t_start ))

result=$(echo "scale=$PRECISION; $NUMBER * $NUMBER" | bc)
elapsed_s=$(echo "scale=6; $elapsed_ns / 1000000000" | bc | sed 's/^\./0./')
flops=$(echo "scale=4; ($ITERATIONS * 1000000000) / $elapsed_ns" | bc)

printf "Число итераций:     %d\n" "$ITERATIONS"
printf "Пример результата:  %s * %s = %s\n" "$NUMBER" "$NUMBER" "$result"
printf "Время выполнения:   %s с\n" "$elapsed_s"
printf "Производительность: %s FLOPS\n" "$flops"
```

Результат работы:
```text
Число итераций:     200
Пример результата:  3.1415926535 * 3.1415926535 = 9.8696044005
Время выполнения:   0.443367 с
Производительность: 451.0930 FLOPS
```

---

### Часть 4. Доработка скрипта инвентаризации оборудования

Доработал скрипт из лабораторной №1, выделив сбор данных об оборудовании в отдельные секции. Сохранено поэтапное разделение: сбор сырых данных во временные файлы `PASSPORT/tmp/*.tmp`, объединение их в итоговый отчет `PASSPORT/inventory.txt`, логирование даты и времени запуска в `PASSPORT/log/report.log` и последующее удаление временных файлов.

Недостающие пакеты (`pciutils`, `dmidecode`) предварительно установил через `apt install`.

Текст скрипта `script_passport_v2.sh`:
```bash
#!/bin/bash

cd "$(dirname "$0")"

mkdir -p PASSPORT/log PASSPORT/tmp

echo "$(date) $(hostname)" > PASSPORT/tmp/host.tmp
{ whoami; who; } > PASSPORT/tmp/users.tmp
{ pwd; ls; } > PASSPORT/tmp/dir.tmp

uname -a > PASSPORT/tmp/kernel.tmp
cat /etc/os-release > PASSPORT/tmp/os.tmp

if which lscpu > /dev/null 2>&1; then
    {
        echo "Модель: $(lscpu | grep -E '^Model name:' | sed -E 's/Model name:\s*//')"
        freq=$(lscpu | grep -E '^CPU max MHz|^CPU MHz' | head -n1 | sed -E 's/.*:\s*//')
        if [[ -z "$freq" ]]; then
            freq=$(lscpu | grep -E 'BIOS Model name' | grep -oE '[0-9]+\.[0-9]+GHz' | head -1)
            [[ -z "$freq" ]] && freq=$(grep -m1 'cpu MHz' /proc/cpuinfo | awk -F: '{printf "%.0f MHz", $2}')
        else
            freq="${freq} MHz"
        fi
        echo "Частота: $freq"
        echo "Логические ядра: $(lscpu | grep -E '^CPU\(s\):' | sed -E 's/CPU\(s\):\s*//')"
        echo "Кэш:"
        lscpu | grep -E 'L[1-4][a-z]? cache:' | sed -E 's/^/  /'
    } > PASSPORT/tmp/cpu.tmp
else
    echo "lscpu не установлена" > PASSPORT/tmp/cpu.tmp
fi

grep -E 'MemTotal:' /proc/meminfo > PASSPORT/tmp/memory.tmp

if which dmidecode > /dev/null 2>&1; then
    {
        echo "Плата: $(dmidecode -s baseboard-product-name 2>/dev/null)"
        echo "BIOS версия: $(dmidecode -s bios-version 2>/dev/null)"
        echo "BIOS дата: $(dmidecode -s bios-release-date 2>/dev/null)"
    } > PASSPORT/tmp/dmi.tmp
else
    echo "dmidecode не установлена" > PASSPORT/tmp/dmi.tmp
fi

if which lspci > /dev/null 2>&1; then
    lspci > PASSPORT/tmp/pci.tmp
else
    echo "lspci не установлена" > PASSPORT/tmp/pci.tmp
fi

# Формирование отчёта
{
    echo "=== Информация о хосте ==="
    cat PASSPORT/tmp/host.tmp
    echo "=== Информация о пользователях ==="
    cat PASSPORT/tmp/users.tmp
    echo "=== Информация о каталоге ==="
    cat PASSPORT/tmp/dir.tmp
    echo "=== Ядро и разрядность ==="
    cat PASSPORT/tmp/kernel.tmp
    echo "=== Версия ОС ==="
    cat PASSPORT/tmp/os.tmp
    echo "=== Процессор ==="
    cat PASSPORT/tmp/cpu.tmp
    echo "=== Физическая память ==="
    cat PASSPORT/tmp/memory.tmp
    echo "=== Материнская плата и BIOS ==="
    cat PASSPORT/tmp/dmi.tmp
    echo "=== Устройства PCI ==="
    cat PASSPORT/tmp/pci.tmp
} > PASSPORT/inventory.txt

echo "Скрипт был запущен: $(date)" >> PASSPORT/log/report.log

find PASSPORT/tmp -type f -name "*.tmp" -delete
```

Сгенерированный отчёт `PASSPORT/inventory.txt`:
```text
=== Информация о хосте ===
Tue Oct 27 20:41:45 UTC 2026 debian-vm
=== Информация о пользователях ===
root
=== Информация о каталоге ===
/root/lab_02
PASSPORT
script221
script222
script223
script224
script225
script226
script23
script_passport.sh
script_passport_v2.sh
=== Ядро и разрядность ===
Linux debian-vm 6.1.0-53-amd64 #1 SMP PREEMPT_DYNAMIC Debian 6.1.187-1 (2026-09-07) x86_64 GNU/Linux
=== Версия ОС ===
PRETTY_NAME="Debian GNU/Linux 12 (bookworm)"
NAME="Debian GNU/Linux"
VERSION_ID="12"
VERSION="12 (bookworm)"
VERSION_CODENAME=bookworm
ID=debian
HOME_URL="https://www.debian.org/"
SUPPORT_URL="https://www.debian.org/support"
BUG_REPORT_URL="https://bugs.debian.org/"
=== Процессор ===
Модель: AMD Ryzen 9 8940HX with Radeon Graphics
Частота: 2.0GHz
Логические ядра: 1
Кэш:
  L1d cache:                               64 KiB (1 instance)
  L1i cache:                               64 KiB (1 instance)
  L2 cache:                                512 KiB (1 instance)
  L3 cache:                                16 MiB (1 instance)
=== Физическая память ===
MemTotal:         839948 kB
=== Материнская плата и BIOS ===
Плата: Incus
BIOS версия: unknown
BIOS дата: 02/02/2022
=== Устройства PCI ===
00:00.0 Host bridge: Intel Corporation 82G33/G31/P35/P31 Express DRAM Controller
00:01.0 PCI bridge: Red Hat, Inc. QEMU PCIe Root port
00:01.1 PCI bridge: Red Hat, Inc. QEMU PCIe Root port
00:01.2 PCI bridge: Red Hat, Inc. QEMU PCIe Root port
00:01.3 PCI bridge: Red Hat, Inc. QEMU PCIe Root port
00:01.4 PCI bridge: Red Hat, Inc. QEMU PCIe Root port
00:01.5 PCI bridge: Red Hat, Inc. QEMU PCIe Root port
00:01.6 PCI bridge: Red Hat, Inc. QEMU PCIe Root port
00:01.7 PCI bridge: Red Hat, Inc. QEMU PCIe Root port
00:02.0 PCI bridge: Red Hat, Inc. QEMU PCIe Root port
00:02.1 PCI bridge: Red Hat, Inc. QEMU PCIe Root port
00:02.2 PCI bridge: Red Hat, Inc. QEMU PCIe Root port
00:02.3 PCI bridge: Red Hat, Inc. QEMU PCIe Root port
00:02.4 PCI bridge: Red Hat, Inc. QEMU PCIe Root port
00:1f.0 ISA bridge: Intel Corporation 82801IB (ICH9) LPC Interface Controller (rev 02)
00:1f.2 SATA controller: Intel Corporation 82801IR/IO/IH (ICH9R/DO/DH) 6 port SATA Controller [AHCI mode] (rev 02)
00:1f.3 SMBus: Intel Corporation 82801I (ICH9 Family) SMBus Controller (rev 02)
01:00.0 Unclassified device [00ff]: Red Hat, Inc. Virtio 1.0 memory balloon (rev 01)
01:00.1 Unclassified device [00ff]: Red Hat, Inc. Virtio 1.0 RNG (rev 01)
01:00.2 Keyboard controller: Red Hat, Inc. Virtio 1.0 input (rev 01)
01:00.3 Input device controller: Red Hat, Inc. Virtio 1.0 input (rev 01)
01:00.4 Communication controller: Red Hat, Inc. Virtio 1.0 socket (rev 01)
01:00.5 Communication controller: Red Hat, Inc. Virtio 1.0 console (rev 01)
01:00.6 USB controller: Red Hat, Inc. QEMU XHCI Host Controller (rev 01)
01:00.7 Multimedia audio controller: Red Hat, Inc. Device 1059 (rev 01)
02:00.0 SCSI storage controller: Red Hat, Inc. Virtio 1.0 SCSI (rev 01)
03:00.0 Unclassified device [0002]: Red Hat, Inc. Virtio 1.0 filesystem (rev 01)
03:00.1 Unclassified device [0002]: Red Hat, Inc. Virtio 1.0 filesystem (rev 01)
04:00.0 VGA compatible controller: Red Hat, Inc. Virtio 1.0 GPU (rev 01)
05:00.0 Ethernet controller: Red Hat, Inc. Virtio 1.0 network device (rev 01)
```

Лог запусков `PASSPORT/log/report.log`:
```text
Скрипт был запущен: Tue Oct 27 20:10:27 UTC 2026
Скрипт был запущен: Tue Oct 27 20:41:45 UTC 2026
```

---

### Часть 5. Работа с модулями ядра

1. С помощью `lsmod` проверил список загруженных модулей и нашел аудио-модуль `snd`.
2. Попытка выгрузить `snd` напрямую через `rmmod snd` выдала ошибку: модуль использовался драйверами `snd_hda_intel`, `snd_hda_codec` и `snd_hda_core`.
3. Выгрузил модули по порядку зависимостей, после чего успешно выгрузил сам `snd`:
```bash
rmmod snd_hda_intel
rmmod snd_hda_codec
rmmod snd_hda_core
rmmod snd
```
4. Для отключения их автоматической загрузки при старте системы создал файл `/etc/modprobe.d/nosound.conf`:
```text
blacklist snd
blacklist snd_hda_intel
blacklist snd_hda_codec
blacklist snd_hda_core
```
5. Загрузил сетевой драйвер `e100` через `modprobe`:
```bash
modprobe e100
```
6. Проверил результат через `lsmod`:
```text
$ lsmod | grep e100
e100                   49152  0
mii                    16384  1 e100
```
Утилита `modprobe` автоматически подтянула необходимый зависимый модуль `mii`.

---

## Ответы на контрольные вопросы

**1. Как определить, сколько параметров пользователь передал в скрипт при запуске?**  
Количество параметров хранится в служебной переменной `$#`. Например: `if [[ $# -ne 2 ]]; then ...; fi`.

**2. Какие недостатки есть у вашего подхода к определению производительности в FLOPS?**  
Главный недостаток — накладные расходы на создание процессов. На каждой итерации bash делает `fork` и `exec`, запуская бинарник `bc` и передавая данные через pipe. Время запуска процесса и работы пайпа на несколько порядков больше времени самого умножения. Кроме того, `bc` производит софтовые вычисления произвольной точности, а не использует аппаратные регистры и инструкции процессора (FPU, SSE, AVX). Также тест работает в один поток и не показывает суммарную мощность многоядерного процессора.

**3. В нашем скрипте инвентаризации мы ради архитектурной чистоты не используем концепцию UNIX-way, которая ориентирована на разработку длинных конвейеров команд. Как можно в конвейере реализовать сразу сбор данных о CPU без промежуточных файлов? Напишите по одному аргументу за и против обоих подходов.**  
Реализация через конвейер:
```bash
lscpu | awk -F': +' '
  /^Model name:/ { m=$2 }
  /^CPU\(s\):/    { c=$2 }
  END { printf "Модель: %s\nЯдер: %s\n", m, c }
' >> PASSPORT/inventory.txt
```
* Конвейер:
  - *За:* работает быстрее, не тратит ресурс диска на создание и удаление временных файлов.
  - *Против:* сложнее отлаживать промежуточный вывод отдельных команд при сбоях.
* Временные файлы:
  - *За:* четкая модульная структура, «сырой» файл можно сохранить для повторного разбора.
  - *Против:* лишние операции дискового ввода-вывода и необходимость подчищать за собой каталог `tmp`.

**4. Утилиты modprobe и insmod нужны для загрузки модулей. В чём между ними разница?**  
`modprobe` — умная утилита, которая принимает только имя модуля, сама ищет файл в `/lib/modules/$(uname -r)/` по базе зависимостей `modules.dep` и автоматически подгружает все необходимые зависимые модули. `insmod` — низкоуровневая команда, которой нужно передать прямой путь к конкретному файлу `.ko`, при этом зависимости она не разрешает и завершится с ошибкой, если зависимые модули еще не загружены.

**5. Предположим, вам необходимо, чтобы в системе использовалась аппаратная реализация алгоритма шифрования AES на CPU. Как определить, поддерживает ли процессор эту функцию?**  
Нужно посмотреть флаги процессора в `/proc/cpuinfo` или выводе `lscpu`:
```bash
grep -m1 -w aes /proc/cpuinfo
# или
lscpu | grep -i aes
```
Наличие флага `aes` подтверждает аппаратную поддержку набора инструкций Intel AES-NI / AMD AES.

**6. В Части 5 п.6 вы загрузили модуль драйвера. Откуда команда modprobe «узнала», где расположен файл этого модуля?**  
Она берет информацию из индексных файлов зависимостей в каталоге `/lib/modules/$(uname -r)/` (файлы `modules.dep` и `modules.dep.bin`). Эти файлы строятся утилитой `depmod` при установке ядра или модулей.

**7. В каких форматах утилита lshw может генерировать отчёты? Для чего могут использоваться отчёты в каждом из форматов?**  
- Обычный текст (по умолчанию) — для просмотра администратором в консоли.
- Краткий (`-short`) — компактный список основных устройств и шин.
- HTML (`-html`) — удобный графический отчет для просмотра в браузере или прикрепления к документации.
- XML (`-xml`) и JSON (`-json`) — структурированные форматы для автоматического парсинга скриптами или импорта в системы учета инвентаря.

**8. Опишите значение полей в выводе команды lsmod.**  
- `Module`: имя загруженного модуля ядра.
- `Size`: размер модуля в оперативной памяти (в байтах).
- `Used by`: количество активных пользователей модуля (процессов или других модулей), а также список зависимых модулей, которые его используют.
