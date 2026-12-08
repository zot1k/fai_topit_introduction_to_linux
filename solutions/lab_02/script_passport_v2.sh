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
