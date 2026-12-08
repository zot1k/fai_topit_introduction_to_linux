#!/bin/bash

mkdir -p PASSPORT/log PASSPORT/tmp

echo "$(date) $(hostname)" > PASSPORT/tmp/host.tmp
{ whoami; who; } > PASSPORT/tmp/users.tmp
{ pwd; ls; } > PASSPORT/tmp/dir.tmp

{
    echo "=== Информация о хосте ==="
    cat PASSPORT/tmp/host.tmp
    echo "=== Информация о пользователях ==="
    cat PASSPORT/tmp/users.tmp
    echo "=== Информация о каталоге ==="
    cat PASSPORT/tmp/dir.tmp
} > PASSPORT/passport.txt

echo "Скрипт был запущен: $(date)" >> PASSPORT/log/report.log

find PASSPORT -type f -name "*.tmp" -delete
