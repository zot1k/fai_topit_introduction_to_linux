# Лабораторная работа №4
### Подсистема хранения Linux: диски, файловые системы, LVM

**Студент:** Джунгуров Давид Владимирович  
**Группа:** К3121  
**ОС / Стенд:** Debian 12 (bookworm) в виртуальной машине Incus  

---

## Цель работы

Освоить подсистему хранения Linux: блочные устройства, разделы, файловые системы, монтирование и автомонтирование, логические тома LVM (линейные, чередующиеся, зеркальные), снапшоты и восстановление после отказа диска. Развить навыки `bash`, доработав скрипт инвентаризации (`script_passport_v4.sh`) так, чтобы он описывал дисковую подсистему системы.

---

## Ход работы

### Часть 1. Подключение диска и монтирование файловой системы

1. Сделал снимок состояния виртуальной машины (`before-lab4`).
2. Остановил ВМ, подключил виртуальный диск `disk1` объёмом 2 ГБ (`lab4-disk1`) и запустил ВМ.
3. Определил имя нового диска (`/dev/sdb`), вывел его объём, размер сектора и количество секторов (`lsblk`, `blockdev --getss`, `blockdev --getsz`):

```text
$ lsblk
NAME   MAJ:MIN RM  SIZE RO TYPE MOUNTPOINTS
sda      8:0    0   10G  0 disk 
├─sda1   8:1    0  100M  0 part /boot/efi
└─sda2   8:2    0  9.9G  0 part /
sdb      8:16   0    2G  0 disk 

$ blockdev --getss /dev/sdb
512
$ blockdev --getsz /dev/sdb
4194304
$ lsblk -bdno NAME,SIZE,LOG-SEC,PHY-SEC /dev/sdb
sdb  2147483648     512     512
```

4. Утилитой `fdisk /dev/sdb` создал таблицу разделов GPT (`g`) и один раздел `/dev/sdb1` размером 1 ГБ (`n`, `1`, первый сектор `2048`, последний `+1G`, `w`). Проверил результат через `lsblk` и `fdisk -l`:

```text
$ lsblk /dev/sdb
NAME   MAJ:MIN RM SIZE RO TYPE MOUNTPOINTS
sdb      8:16   0   2G  0 disk 
└─sdb1   8:17   0   1G  0 part 

$ fdisk -l /dev/sdb
Disk /dev/sdb: 2 GiB, 2147483648 bytes, 4194304 sectors
Disk model: QEMU HARDDISK   
Units: sectors of 1 * 512 = 512 bytes
Sector size (logical/physical): 512 bytes / 512 bytes
I/O size (minimum/optimal): 512 bytes / 512 bytes
Disklabel type: gpt
Disk identifier: 532A8DAF-0290-9D46-AB19-945927C97ED1

Device     Start     End Sectors Size Type
/dev/sdb1   2048 2099199 2097152   1G Linux filesystem
```

5. На разделе `/dev/sdb1` создал файловую систему `ext4` и определил её UUID:

```text
$ mkfs.ext4 /dev/sdb1
mke2fs 1.47.0 (5-Feb-2023)
Discarding device blocks: done                            
Creating filesystem with 262144 4k blocks and 65536 inodes
Filesystem UUID: 6eb29bec-e786-449b-baba-1dac62f90455
Superblock backups stored on blocks: 
	32768, 98304, 163840, 229376

Allocating group tables: done                            
Writing inode tables: done                            
Creating journal (8192 blocks): done
Writing superblocks and filesystem accounting information: done

$ blkid /dev/sdb1
/dev/sdb1: UUID="6eb29bec-e786-449b-baba-1dac62f90455" BLOCK_SIZE="4096" TYPE="ext4" PARTUUID="ed47732b-8621-2044-8b4f-ad9105e1b8f5"
```

6. Создал каталог `/mnt/disk1`, смонтировал в него раздел и проверил точку монтирования:

```text
$ mkdir -p /mnt/disk1 && mount /dev/sdb1 /mnt/disk1
$ findmnt /mnt/disk1
TARGET     SOURCE    FSTYPE OPTIONS
/mnt/disk1 /dev/sdb1 ext4   rw,relatime
```

7. Скопировал на новый диск файл `/etc/os-release` и убедился, что он доступен:

```text
$ cp /etc/os-release /mnt/disk1/os-release.bak
$ ls -la /mnt/disk1
total 28
drwxr-xr-x 3 root root  4096 Dec  3 17:36 .
drwxr-xr-x 3 root root  4096 Dec  3 17:36 ..
drwx------ 2 root root 16384 Dec  3 17:36 lost+found
-rw-r--r-- 1 root root   267 Dec  3 17:36 os-release.bak
```

8. Вывел свободное место на всех смонтированных ФС (`df -h`):

```text
$ df -h
Filesystem      Size  Used Avail Use% Mounted on
udev            368M     0  368M   0% /dev
tmpfs            83M  636K   82M   1% /run
/dev/sda2       9.6G  1.2G  8.4G  13% /
tmpfs           411M     0  411M   0% /dev/shm
tmpfs           5.0M     0  5.0M   0% /run/lock
efivarfs        256K   28K  224K  12% /sys/firmware/efi/efivars
/dev/sda1        99M   12M   87M  12% /boot/efi
tmpfs            50M   22M   29M  44% /run/incus_agent
/dev/sdb1       974M   28K  907M   1% /mnt/disk1
```

---

### Часть 2. Получение информации и изменение параметров файловой системы

1. Определил устройство корневой файловой системы:

```text
$ findmnt -no SOURCE /
/dev/sda2
```

2. Вывод `tune2fs -l /dev/sda2` (фрагмент с требуемыми параметрами):

```text
$ tune2fs -l /dev/sda2
Filesystem volume name:   rootfs
Last mounted on:          /
Filesystem UUID:          29c4ea8f-c0ea-4874-ac0e-b403a0d4670b
Filesystem magic number:  0xEF53
...
Filesystem state:         clean
Errors behavior:          Continue
Filesystem OS type:       Linux
Inode count:              1278720
Block count:              2595579
Reserved block count:     0
Overhead clusters:        98777
Free blocks:              2196658
Free inodes:              1251741
First block:              0
Block size:               4096
...
Filesystem created:       Wed Oct 14 05:27:38 2026
Last mount time:          Thu Dec  3 17:36:39 2026
Last write time:          Wed Oct 14 05:27:48 2026
Mount count:              41
Maximum mount count:      -1
```

Сводка 9 параметров корневой ФС (`/dev/sda2`):
- **Магическое число ФС:** `0xEF53`
- **Состояние ФС (Filesystem state):** `clean`
- **Число inode:** `1278720`
- **Число блоков:** `2595579` (размер блока — `4096` байт)
- **Зарезервированных блоков для root:** `0`
- **Свободных блоков:** `2196658`
- **Свободных inode:** `1251741`
- **Время последней записи:** `Wed Oct 14 05:27:48 2026`
- **Число монтирований с последней проверки:** `41`

3. Вывел информацию об inode и свободном месте корневого раздела (`df -i /`, `df -h /`):

```text
$ df -i /
Filesystem      Inodes IUsed   IFree IUse% Mounted on
/dev/sda2      1278720 26988 1251732    3% /

$ df -h /
Filesystem      Size  Used Avail Use% Mounted on
/dev/sda2       9.6G  1.2G  8.4G  13% /
```

4. Изменил долю резервируемых блоков для суперпользователя на `/dev/sdb1` (`/mnt/disk1`) с 5 % до 1 % (`tune2fs -m 1 /dev/sdb1`):

```text
# До изменения:
$ tune2fs -l /dev/sdb1 | grep -E "Block count|Reserved block count|Free blocks|Block size"
Block count:              262144
Reserved block count:     13107
Free blocks:              249189
Block size:               4096

$ tune2fs -m 1 /dev/sdb1
tune2fs 1.47.0 (5-Feb-2023)
Setting reserved blocks percentage to 1% (2621 blocks)

# После изменения:
$ tune2fs -l /dev/sdb1 | grep -E "Block count|Reserved block count|Free blocks|Block size"
Block count:              262144
Reserved block count:     2621
Free blocks:              249189
Block size:               4096

$ df -h /mnt/disk1
Filesystem      Size  Used Avail Use% Mounted on
/dev/sdb1       974M   28K  948M   1% /mnt/disk1
```

Число зарезервированных блоков уменьшилось с `13107` (5 %) до `2621` (1 %), а доступное обычному пользователю пространство выросло с `907M` до `948M`.

---

### Часть 3. Изменение размера раздела и файловой системы

1. Размонтировал `/mnt/disk1` и зафиксировал размеры до изменения:

```text
$ df -h /mnt/disk1
Filesystem      Size  Used Avail Use% Mounted on
/dev/sdb1       974M   28K  948M   1% /mnt/disk1

$ umount /mnt/disk1
$ fdisk -l /dev/sdb
Disk /dev/sdb: 2 GiB, 2147483648 bytes, 4194304 sectors
...
Device     Start     End Sectors Size Type
/dev/sdb1   2048 2099199 2097152   1G Linux filesystem
```

2. Пересоздал раздел `/dev/sdb1` в `fdisk` с тем же начальным сектором (`2048`) до конца диска (`4192255`), сохранив сигнатуру `ext4` (ответ `N` на удаление сигнатуры):

```text
$ fdisk -l /dev/sdb
Disk /dev/sdb: 2 GiB, 2147483648 bytes, 4194304 sectors
Disk model: QEMU HARDDISK   
Units: sectors of 1 * 512 = 512 bytes
Sector size (logical/physical): 512 bytes / 512 bytes
I/O size (minimum/optimal): 512 bytes / 512 bytes
Disklabel type: gpt
Disk identifier: 532A8DAF-0290-9D46-AB19-945927C97ED1

Device     Start     End Sectors Size Type
/dev/sdb1   2048 4192255 4190208   2G Linux filesystem
```

3–4. Проверил ФС и расширил её до максимально доступного размера:

```text
$ e2fsck -f /dev/sdb1
e2fsck 1.47.0 (5-Feb-2023)
Pass 1: Checking inodes, blocks, and sizes
Pass 2: Checking directory structure
Pass 3: Checking directory connectivity
Pass 4: Checking reference counts
Pass 5: Checking group summary information
/dev/sdb1: 12/65536 files (0.0% non-contiguous), 12956/262144 blocks

$ resize2fs /dev/sdb1
resize2fs 1.47.0 (5-Feb-2023)
Resizing the filesystem on /dev/sdb1 to 523776 (4k) blocks.
The filesystem on /dev/sdb1 is now 523776 (4k) blocks long.
```

5. Смонтировал ФС заново, проверил выросший размер и целостность скопированного файла:

```text
$ mount /dev/sdb1 /mnt/disk1
$ df -h /mnt/disk1
Filesystem      Size  Used Avail Use% Mounted on
/dev/sdb1       2.0G   28K  1.9G   1% /mnt/disk1

$ diff -u /etc/os-release /mnt/disk1/os-release.bak && echo "FILE_INTACT=OK"
FILE_INTACT=OK
```

---

### Часть 4. Логические тома LVM

1. Установил пакет `lvm2`. Подключил к ВМ 7 дисков по 2 ГБ (`d1`–`d7`), которые определились по серийным номерам как `/dev/sdb`–`/dev/sdh` (ранее подключённый `disk1` получил имя `/dev/sdi`):

```text
$ lsblk -o NAME,SIZE,TYPE,SERIAL,MODEL
NAME    SIZE TYPE SERIAL      MODEL
sda      10G disk incus_root  QEMU HARDDISK
├─sda1  100M part             
└─sda2  9.9G part             
sdb       2G disk incus_d1    QEMU HARDDISK
sdc       2G disk incus_d2    QEMU HARDDISK
sdd       2G disk incus_d3    QEMU HARDDISK
sde       2G disk incus_d4    QEMU HARDDISK
sdf       2G disk incus_d5    QEMU HARDDISK
sdg       2G disk incus_d6    QEMU HARDDISK
sdh       2G disk incus_d7    QEMU HARDDISK
sdi       2G disk incus_disk1 QEMU HARDDISK
└─sdi1    2G part             
```

2–3. Создал на `d1`–`d7` (`/dev/sdb`–`/dev/sdh`) GPT-разделы на 100 % объёма с типом `Linux LVM` (`e6d6d379-f507-44c2-a23c-238f2a3df928`) и инициализировал физические тома:

```text
$ pvcreate /dev/sdb1 /dev/sdc1 /dev/sdd1 /dev/sde1 /dev/sdf1 /dev/sdg1 /dev/sdh1
$ pvs
  PV         VG Fmt  Attr PSize  PFree 
  /dev/sdb1     lvm2 ---  <2.00g <2.00g
  /dev/sdc1     lvm2 ---  <2.00g <2.00g
  /dev/sdd1     lvm2 ---  <2.00g <2.00g
  /dev/sde1     lvm2 ---  <2.00g <2.00g
  /dev/sdf1     lvm2 ---  <2.00g <2.00g
  /dev/sdg1     lvm2 ---  <2.00g <2.00g
  /dev/sdh1     lvm2 ---  <2.00g <2.00g
```

4–6. Создал группы томов и логические тома:
- `gr01` (`d1`, `d2`): линейный том `lv_linear` на `3G` -> `ext4` -> `/mnt/vol1` (размер PE = `4.00 MiB`).
- `gr02` (`d3`, `d4`): чередующийся том `lv_stripe` (`-i 2 -I 64 -l 100%FREE`) -> `ext4` -> `/mnt/vol2`.
- `gr03` (`d5`, `d6`): зеркальный том `lv_mirror` (`--type raid1 -m 1 -L 1G`) -> синхронизация до `100.00` -> `ext4` -> `/mnt/vol3`.

```bash
vgcreate gr01 /dev/sdb1 /dev/sdc1
lvcreate -L 3G -n lv_linear gr01
mkfs.ext4 /dev/gr01/lv_linear
mkdir -p /mnt/vol1 && mount /dev/gr01/lv_linear /mnt/vol1

vgcreate gr02 /dev/sdd1 /dev/sde1
lvcreate -i 2 -I 64 -l 100%FREE -n lv_stripe gr02
mkfs.ext4 /dev/gr02/lv_stripe
mkdir -p /mnt/vol2 && mount /dev/gr02/lv_stripe /mnt/vol2

vgcreate gr03 /dev/sdf1 /dev/sdg1
lvcreate --type raid1 -m 1 -L 1G -n lv_mirror gr03
lvs -a -o name,copy_percent,devices gr03
mkfs.ext4 /dev/gr03/lv_mirror
mkdir -p /mnt/vol3 && mount /dev/gr03/lv_mirror /mnt/vol3
```

7. Сводные выводы `lsblk`, `vgs`, `vgdisplay`, `lvs`, `lvdisplay`, `df -hT` для созданных томов:

```text
$ lsblk
NAME                        MAJ:MIN RM  SIZE RO TYPE MOUNTPOINTS
sda                           8:0    0   10G  0 disk 
├─sda1                        8:1    0  100M  0 part /boot/efi
└─sda2                        8:2    0  9.9G  0 part /
sdb                           8:16   0    2G  0 disk 
└─sdb1                        8:17   0    2G  0 part 
  └─gr01-lv_linear          254:0    0    3G  0 lvm  /mnt/vol1
sdc                           8:32   0    2G  0 disk 
└─sdc1                        8:33   0    2G  0 part 
  └─gr01-lv_linear          254:0    0    3G  0 lvm  /mnt/vol1
sdd                           8:48   0    2G  0 disk 
└─sdd1                        8:49   0    2G  0 part 
  └─gr02-lv_stripe          254:1    0    4G  0 lvm  /mnt/vol2
sde                           8:64   0    2G  0 disk 
└─sde1                        8:65   0    2G  0 part 
  └─gr02-lv_stripe          254:1    0    4G  0 lvm  /mnt/vol2
sdf                           8:80   0    2G  0 disk 
└─sdf1                        8:81   0    2G  0 part 
  ├─gr03-lv_mirror_rmeta_0  254:2    0    4M  0 lvm  
  │ └─gr03-lv_mirror        254:6    0    1G  0 lvm  /mnt/vol3
  └─gr03-lv_mirror_rimage_0 254:3    0    1G  0 lvm  
    └─gr03-lv_mirror        254:6    0    1G  0 lvm  /mnt/vol3
sdg                           8:96   0    2G  0 disk 
└─sdg1                        8:97   0    2G  0 part 
  ├─gr03-lv_mirror_rmeta_1  254:4    0    4M  0 lvm  
  │ └─gr03-lv_mirror        254:6    0    1G  0 lvm  /mnt/vol3
  └─gr03-lv_mirror_rimage_1 254:5    0    1G  0 lvm  
    └─gr03-lv_mirror        254:6    0    1G  0 lvm  /mnt/vol3
sdh                           8:112  0    2G  0 disk 
└─sdh1                        8:113  0    2G  0 part 
sdi                           8:128  0    2G  0 disk 
└─sdi1                        8:129  0    2G  0 part 

$ vgs
  VG   #PV #LV #SN Attr   VSize VFree   
  gr01   2   1   0 wz--n- 3.99g 1016.00m
  gr02   2   1   0 wz--n- 3.99g       0 
  gr03   2   1   0 wz--n- 3.99g    1.98g

$ vgdisplay
  --- Volume group ---
  VG Name               gr03
  VG Size               3.99 GiB
  PE Size               4.00 MiB
  Total PE              1022
  Alloc PE / Size       514 / <2.01 GiB
  Free  PE / Size       508 / 1.98 GiB
  VG UUID               sAgXrv-M5Q2-F03c-yfN5-nst8-ZLtO-N69wef

  --- Volume group ---
  VG Name               gr02
  VG Size               3.99 GiB
  PE Size               4.00 MiB
  Total PE              1022
  Alloc PE / Size       1022 / 3.99 GiB
  Free  PE / Size       0 / 0   
  VG UUID               dGO3U1-2zq3-KeAs-lk6g-IrNL-Cf2b-pGfyQX

  --- Volume group ---
  VG Name               gr01
  VG Size               3.99 GiB
  PE Size               4.00 MiB
  Total PE              1022
  Alloc PE / Size       768 / 3.00 GiB
  Free  PE / Size       254 / 1016.00 MiB
  VG UUID               btP4gr-pEgN-SZ2G-3sEu-5UuQ-PD3c-YQ1SoN

$ lvs -a -o +segtype,devices
  LV                   VG   Attr       LSize Pool Origin Data%  Meta%  Move Log Cpy%Sync Convert Type    Devices                                    
  lv_linear            gr01 -wi-ao---- 3.00g                                                     linear  /dev/sdb1(0)                               
  lv_linear            gr01 -wi-ao---- 3.00g                                                     linear  /dev/sdc1(0)                               
  lv_stripe            gr02 -wi-ao---- 3.99g                                                     striped /dev/sdd1(0),/dev/sde1(0)                  
  lv_mirror            gr03 rwi-aor--- 1.00g                                    100.00           raid1   lv_mirror_rimage_0(0),lv_mirror_rimage_1(0)
  [lv_mirror_rimage_0] gr03 iwi-aor--- 1.00g                                                     linear  /dev/sdf1(1)                               
  [lv_mirror_rimage_1] gr03 iwi-aor--- 1.00g                                                     linear  /dev/sdg1(1)                               
  [lv_mirror_rmeta_0]  gr03 ewi-aor--- 4.00m                                                     linear  /dev/sdf1(0)                               
  [lv_mirror_rmeta_1]  gr03 ewi-aor--- 4.00m                                                     linear  /dev/sdg1(0)                               

$ lvdisplay
  --- Logical volume ---
  LV Path                /dev/gr03/lv_mirror
  LV Name                lv_mirror
  VG Name                gr03
  LV UUID                aweTSz-ZaHH-kClp-WOzl-HDdt-mVti-vOsXne
  LV Status              available
  LV Size                1.00 GiB
  Current LE             256
  Mirrored volumes       2

  --- Logical volume ---
  LV Path                /dev/gr02/lv_stripe
  LV Name                lv_stripe
  VG Name                gr02
  LV UUID                KCLADR-PV2E-e2jE-Ld5e-a764-izj3-kY3DmV
  LV Status              available
  LV Size                3.99 GiB
  Current LE             1022

  --- Logical volume ---
  LV Path                /dev/gr01/lv_linear
  LV Name                lv_linear
  VG Name                gr01
  LV UUID                y79kRf-fcYw-1wMq-9lD1-vYhW-KAyh-NDR60k
  LV Status              available
  LV Size                3.00 GiB
  Current LE             768

$ df -hT
Filesystem                 Type      Size  Used Avail Use% Mounted on
udev                       devtmpfs  369M     0  369M   0% /dev
tmpfs                      tmpfs      83M  732K   82M   1% /run
/dev/sda2                  ext4      9.6G  1.2G  8.4G  13% /
tmpfs                      tmpfs     411M     0  411M   0% /dev/shm
tmpfs                      tmpfs     5.0M     0  5.0M   0% /run/lock
efivarfs                   efivarfs  256K   37K  215K  15% /sys/firmware/efi/efivars
/dev/sda1                  vfat       99M   12M   87M  12% /boot/efi
tmpfs                      tmpfs      50M   22M   29M  44% /run/incus_agent
/dev/mapper/gr01-lv_linear ext4      2.9G   24K  2.8G   1% /mnt/vol1
/dev/mapper/gr02-lv_stripe ext4      3.9G   24K  3.7G   1% /mnt/vol2
/dev/mapper/gr03-lv_mirror ext4      974M   24K  907M   1% /mnt/vol3
```

8–9. Расширил `gr01/lv_linear` на лету за счёт `d7` (`/dev/sdh1`) и записал тестовый файл `/mnt/vol1/data.txt`:

```text
# До расширения:
$ lsblk /dev/sdb /dev/sdc /dev/sdh
sdb                  8:16   0   2G  0 disk 
└─sdb1               8:17   0   2G  0 part 
  └─gr01-lv_linear 254:0    0   3G  0 lvm  /mnt/vol1
sdc                  8:32   0   2G  0 disk 
└─sdc1               8:33   0   2G  0 part 
  └─gr01-lv_linear 254:0    0   3G  0 lvm  /mnt/vol1
sdh                  8:112  0   2G  0 disk 
└─sdh1               8:113  0   2G  0 part 

$ lvs gr01
  LV        VG   Attr       LSize Pool Origin Data%  Meta%  Move Log Cpy%Sync Convert
  lv_linear gr01 -wi-ao---- 3.00g                                                    

$ df -h /mnt/vol1
Filesystem                  Size  Used Avail Use% Mounted on
/dev/mapper/gr01-lv_linear  2.9G   24K  2.8G   1% /mnt/vol1

# Команды расширения:
$ vgextend gr01 /dev/sdh1
  Volume group "gr01" successfully extended
$ lvextend -r -L +1G /dev/gr01/lv_linear
  Size of logical volume gr01/lv_linear changed from 3.00 GiB (768 extents) to 4.00 GiB (1024 extents).
  Logical volume gr01/lv_linear successfully resized.
resize2fs 1.47.0 (5-Feb-2023)
Filesystem at /dev/mapper/gr01-lv_linear is mounted on /mnt/vol1; on-line resizing required
old_desc_blocks = 1, new_desc_blocks = 1
The filesystem on /dev/mapper/gr01-lv_linear is now 1048576 (4k) blocks long.

# После расширения:
$ lsblk /dev/sdb /dev/sdc /dev/sdh
sdb                  8:16   0   2G  0 disk 
└─sdb1               8:17   0   2G  0 part 
  └─gr01-lv_linear 254:0    0   4G  0 lvm  /mnt/vol1
sdc                  8:32   0   2G  0 disk 
└─sdc1               8:33   0   2G  0 part 
  └─gr01-lv_linear 254:0    0   4G  0 lvm  /mnt/vol1
sdh                  8:112  0   2G  0 disk 
└─sdh1               8:113  0   2G  0 part 
  └─gr01-lv_linear 254:0    0   4G  0 lvm  /mnt/vol1

$ lvs -a -o +segtype,devices gr01
  LV        VG   Attr       LSize Pool Origin Data%  Meta%  Move Log Cpy%Sync Convert Type   Devices     
  lv_linear gr01 -wi-ao---- 4.00g                                                     linear /dev/sdb1(0)
  lv_linear gr01 -wi-ao---- 4.00g                                                     linear /dev/sdc1(0)
  lv_linear gr01 -wi-ao---- 4.00g                                                     linear /dev/sdh1(0)

$ vgs gr01
  VG   #PV #LV #SN Attr   VSize  VFree 
  gr01   3   1   0 wz--n- <5.99g <1.99g

$ df -h /mnt/vol1
Filesystem                  Size  Used Avail Use% Mounted on
/dev/mapper/gr01-lv_linear  3.9G   24K  3.7G   1% /mnt/vol1
```

В `/mnt/vol1/data.txt` записаны тестовые строки; в `gr01` осталось `<1.99g` свободного места (`VFree`) для снапшота в Части 6.

---

### Часть 5. Автоматическое монтирование

1. Перед редактированием создал копию `/etc/fstab.bak`. В `/etc/fstab` добавил записи для `/dev/mapper/gr01-lv_linear`, `/dev/mapper/gr02-lv_stripe` и `/dev/mapper/gr03-lv_mirror` с опцией `nofail`:

```text
LABEL=rootfs  /         ext4  defaults  0 0
LABEL=UEFI    /boot/efi vfat  defaults  0 0
/dev/mapper/gr01-lv_linear  /mnt/vol1  ext4  defaults,nofail,x-systemd.device-timeout=5  0  2
/dev/mapper/gr02-lv_stripe  /mnt/vol2  ext4  defaults,nofail,x-systemd.device-timeout=5  0  2
/dev/mapper/gr03-lv_mirror  /mnt/vol3  ext4  defaults,nofail,x-systemd.device-timeout=5  0  2
```

2. Проверил записи до перезагрузки (`umount /mnt/vol1 /mnt/vol2 /mnt/vol3 && mount -a && systemctl daemon-reload && findmnt --verify`):

```text
$ findmnt --verify
/
   [W] recommended root FS passno is 1 (current is 0)

0 parse errors, 0 errors, 1 warning
```

3. После перезагрузки ВМ (`incus restart debian-vm`) все три тома смонтировались автоматически (`findmnt`, `df -h`):

```text
$ findmnt | grep /mnt/vol
├─/mnt/vol1                    /dev/mapper/gr01-lv_linear ext4    rw,relatime
├─/mnt/vol2                    /dev/mapper/gr02-lv_stripe ext4    rw,relatime,stripe=32
└─/mnt/vol3                    /dev/mapper/gr03-lv_mirror ext4    rw,relatime

$ df -h
Filesystem                  Size  Used Avail Use% Mounted on
udev                        366M     0  366M   0% /dev
tmpfs                        83M  800K   82M   1% /run
/dev/sda2                   9.6G  1.2G  8.4G  13% /
tmpfs                       411M     0  411M   0% /dev/shm
tmpfs                       5.0M     0  5.0M   0% /run/lock
efivarfs                    256K   43K  209K  17% /sys/firmware/efi/efivars
/dev/mapper/gr01-lv_linear  3.9G   28K  3.7G   1% /mnt/vol1
/dev/sda1                    99M   12M   87M  12% /boot/efi
/dev/mapper/gr02-lv_stripe  3.9G   24K  3.7G   1% /mnt/vol2
/dev/mapper/gr03-lv_mirror  974M   24K  907M   1% /mnt/vol3
tmpfs                        50M   22M   29M  44% /run/incus_agent
```

---

### Часть 6. Отказоустойчивость и снапшоты

#### Сценарий А. Авария диска в зеркале

1–3. На `/mnt/vol3` создал файл `/mnt/vol3/mirror_test.txt`, сделал снимок ВМ `before-part6`, выключил ВМ, удалил диск `d6` и добавил новый диск `d8` (2 ГБ).
4–6. После запуска ВМ загрузилась штатно (благодаря `nofail`), `/mnt/vol3` не смонтирован. Выполнил диагностику:

```text
$ findmnt /mnt/vol3 || echo "/mnt/vol3 is NOT mounted"
/mnt/vol3 is NOT mounted

$ journalctl -b | grep -iE "gr03|lv_mirror|vol3"
Dec 03 17:44:17 debian-vm systemd[1]: Expecting device dev-mapper-gr03\x2dlv_mirror.device - /dev/mapper/gr03-lv_mirror...
Dec 03 17:44:17 debian-vm lvm[250]:   WARNING: VG gr03 is missing PV Bc5Nha-20n5-54tW-1jFz-7Mxa-VM3J-X6677q (last written to /dev/sdg1).
Dec 03 17:44:18 debian-vm lvm[305]: PV /dev/sdf1 online, VG gr03 incomplete (need 1).

$ pvs
  WARNING: Couldn't find device with uuid Bc5Nha-20n5-54tW-1jFz-7Mxa-VM3J-X6677q.
  WARNING: VG gr03 is missing PV Bc5Nha-20n5-54tW-1jFz-7Mxa-VM3J-X6677q (last written to /dev/sdg1).
  PV         VG   Fmt  Attr PSize  PFree   
  /dev/sdb1  gr01 lvm2 a--  <2.00g       0 
  /dev/sdc1  gr01 lvm2 a--  <2.00g       0 
  /dev/sdd1  gr02 lvm2 a--  <2.00g       0 
  /dev/sde1  gr02 lvm2 a--  <2.00g       0 
  /dev/sdf1  gr03 lvm2 a--  <2.00g 1016.00m
  /dev/sdg1  gr01 lvm2 a--  <2.00g   <1.99g
  [unknown]  gr03 lvm2 a-m  <2.00g 1016.00m

$ lvs -a -o+devices
  LV                   VG   Attr       LSize Pool Origin Data%  Meta%  Move Log Cpy%Sync Convert Devices                                    
  ...
  lv_mirror            gr03 rwi---r-p- 1.00g                                                     lv_mirror_rimage_0(0),lv_mirror_rimage_1(0)
  [lv_mirror_rimage_0] gr03 Iwi---r--- 1.00g                                                     /dev/sdf1(1)                               
  [lv_mirror_rimage_1] gr03 Iwi---r-p- 1.00g                                                     [unknown](1)                               
  [lv_mirror_rmeta_0]  gr03 ewi---r--- 4.00m                                                     /dev/sdf1(0)                               
  [lv_mirror_rmeta_1]  gr03 ewi---r-p- 4.00m                                                     [unknown](0)                               
```

*(Примечание: после удаления `d6` диск `d7` сместился с `/dev/sdh` на `/dev/sdg`, но `gr01` остался полностью работоспособным, так как LVM опирается на UUID PV, а не на имена `/dev/sdX`. Новый диск `d8` получил имя `/dev/sdh`.)*

7–9. Последовательность команд аварийной активации и восстановления зеркала:

```bash
# Аварийная активация и проверка данных
vgchange -ay --activationmode degraded gr03
mount /dev/gr03/lv_mirror /mnt/vol3
cat /mnt/vol3/mirror_test.txt

# Разметка d8 (/dev/sdh), создание PV, восстановление зеркала и очистка потерянного PV
printf "g\nn\n1\n\n\nt\nlvm\np\nw\n" | fdisk /dev/sdh
pvcreate /dev/sdh1
vgextend gr03 /dev/sdh1
lvconvert --repair -y gr03/lv_mirror
vgreduce --removemissing gr03
lvs -a -o name,copy_percent,devices gr03
```

Результат проверки после восстановления:

```text
$ cat /mnt/vol3/mirror_test.txt
Important mirror data created before disk failure test

$ lvs -a -o name,copy_percent,devices gr03
  LV                   Cpy%Sync Devices                                    
  lv_mirror            100.00   lv_mirror_rimage_0(0),lv_mirror_rimage_1(0)
  [lv_mirror_rimage_0]          /dev/sdf1(1)                               
  [lv_mirror_rimage_1]          /dev/sdh1(1)                               
  [lv_mirror_rmeta_0]           /dev/sdf1(0)                               
  [lv_mirror_rmeta_1]           /dev/sdh1(0)                               
```

#### Сценарий Б. Резервная копия активно изменяемых данных

1–5. Последовательность команд сценария:

```bash
# Консоль 2: непрерывная запись времени каждые 3 секунды
while true; do date >> /mnt/vol1/live.txt; sleep 3; done

# Консоль 1: создание снапшота, монтирование RO, сравнение, удаление
vgs gr01
lvcreate -s -n snap1 -L 1G /dev/gr01/lv_linear
mkdir -p /mnt/snap
mount -o ro /dev/gr01/snap1 /mnt/snap

# После остановки записи (Ctrl+C во второй консоли):
wc -l /mnt/snap/live.txt /mnt/vol1/live.txt
diff -u /mnt/snap/live.txt /mnt/vol1/live.txt
lvs gr01

umount /mnt/snap
lvremove -y /dev/gr01/snap1
```

Вывод сравнения файлов и состояния снапшота:

```text
$ lvcreate -s -n snap1 -L 1G /dev/gr01/lv_linear
  Logical volume "snap1" created.

$ lvs gr01
  LV        VG   Attr       LSize Pool Origin    Data%  Meta%  Move Log Cpy%Sync Convert
  lv_linear gr01 owi-aos--- 4.00g                                                       
  snap1     gr01 swi-a-s--- 1.00g      lv_linear 0.01                                   

$ wc -l /mnt/snap/live.txt /mnt/vol1/live.txt
  3 /mnt/snap/live.txt
  5 /mnt/vol1/live.txt
  8 total

$ diff -u /mnt/snap/live.txt /mnt/vol1/live.txt
--- /mnt/snap/live.txt	2026-12-03 17:45:03.320001873 +0000
+++ /mnt/vol1/live.txt	2026-12-03 17:45:09.328002108 +0000
@@ -1,3 +1,5 @@
 Thu Dec  3 17:44:57 UTC 2026
 Thu Dec  3 17:45:00 UTC 2026
 Thu Dec  3 17:45:03 UTC 2026
+Thu Dec  3 17:45:06 UTC 2026
+Thu Dec  3 17:45:09 UTC 2026

$ umount /mnt/snap && lvremove -y /dev/gr01/snap1
  Logical volume "snap1" successfully removed.
```

---

### Часть 7. Доработка скрипта инвентаризации (`script_passport_v4.sh`)

Скопировал `script_passport_v3.sh` в `script_passport_v4.sh` с сохранением этапов (проверка прав/инструментов, сбор сырых данных в `PASSPORT/tmp`, формирование отчёта, логирование с версией `v4`) и функций (`usage`, `die`, `cleanup`, `check_privileges`, `check_tool`, `write_section`, `log_run`). Добавил 5 разделов: **«Диски»**, **«Разделы»**, **«Файловые системы»**, **«Точки монтирования»** (со сверкой `/etc/fstab`) и **«LVM»**. Для надёжного разбора использовал `LC_ALL=C` и `lsblk -P` (без хрупкой привязки к номерам строк).

#### Листинг `script_passport_v4.sh`

```bash
#!/bin/bash

# Каталог запуска скрипта
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$SCRIPT_DIR" || exit 1

REPORT_FILE="${1:-PASSPORT/inventory.txt}"
LOG_DIR="PASSPORT/log"
TMP_DIR="PASSPORT/tmp"

# 1. Функция вывода справки
usage() {
    cat << USAGE_EOF
Использование: $0 [путь_к_файлу_отчета]
Параметры:
  [путь_к_файлу_отчета]  Путь для сохранения отчета (по умолчанию: PASSPORT/inventory.txt)
  -h, --help             Показать эту справку и выйти
USAGE_EOF
    exit 0
}

if [[ "$1" == "-h" || "$1" == "--help" ]]; then
    usage
fi

# 2. Функция обработки критических ошибок
die() {
    echo "Ошибка: $1" >&2
    exit "${2:-1}"
}

# 3. Функция очистки временных файлов
cleanup() {
    rm -rf "$TMP_DIR"
}
trap cleanup EXIT INT TERM

# 4. Функция проверки привилегий
check_privileges() {
    if [[ $EUID -eq 0 ]]; then
        SUDO_CMD=""
        RUN_AS_MODE="root"
    elif id -nG 2>/dev/null | grep -qE '\b(sudo|wheel)\b'; then
        if ! command -v sudo >/dev/null 2>&1; then
            die "Утилита sudo не найдена в системе." 2
        fi

        # Валидируем полномочия sudo в открытую, без подавления запроса пароля
        echo "Запуск от пользователя $(whoami). Проверка прав sudo..."
        if sudo -v; then
            SUDO_CMD="sudo"
            RUN_AS_MODE="sudo (пользователь $(whoami))"
        else
            die "Пользователь $(whoami) состоит в группе sudo, но подтвердить привилегии не удалось." 2
        fi
    else
        die "Недостаточно прав для запуска. Пользователь $(whoami) не состоит в группе sudo и не является root." 2
    fi
}

# 5. Функция проверки наличия утилит
check_tool() {
    local cmd="$1"
    local pkg="$2"
    if ! command -v "$cmd" >/dev/null 2>&1; then
        echo "Внимание: утилита '$cmd' не найдена. Рекомендуется установить пакет '$pkg'." >&2
        return 1
    fi
    return 0
}

# 6. Функция записи секции в итоговый отчет
write_section() {
    local title="$1"
    local file="$2"
    {
        echo "=== $title ==="
        if [[ -s "$file" ]]; then
            cat "$file"
        else
            echo "Нет данных"
        fi
        echo ""
    } >> "$REPORT_FILE"
}

# 7. Функция логирования
log_run() {
    mkdir -p "$LOG_DIR"
    echo "[$(date '+%Y-%m-%d %H:%M:%S')] Версия формата отчёта: v4 | Отчёт: $REPORT_FILE | Запуск от: $(whoami) ($RUN_AS_MODE)" >> "$LOG_DIR/report.log"
}

# Вспомогательная функция разбора пары KEY="VALUE" из вывода lsblk -P
parse_lsblk_line() {
    local line="$1"
    local key val
    LSBLK_NAME="" LSBLK_PATH="" LSBLK_SIZE="" LSBLK_MODEL=""
    LSBLK_PKNAME="" LSBLK_TYPE="" LSBLK_PTTYPE="" LSBLK_PARTUUID=""
    LSBLK_FSTYPE="" LSBLK_UUID="" LSBLK_LABEL="" LSBLK_MOUNTPOINT=""

    while [[ "$line" =~ ([A-Z0-9_%]+)=\"([^\"]*)\"(.*) ]]; do
        key="${BASH_REMATCH[1]}"
        val="${BASH_REMATCH[2]}"
        line="${BASH_REMATCH[3]}"
        case "$key" in
            NAME) LSBLK_NAME="$val" ;;
            PATH) LSBLK_PATH="$val" ;;
            SIZE) LSBLK_SIZE="$val" ;;
            MODEL) LSBLK_MODEL="$val" ;;
            PKNAME) LSBLK_PKNAME="$val" ;;
            TYPE) LSBLK_TYPE="$val" ;;
            PTTYPE) LSBLK_PTTYPE="$val" ;;
            PARTUUID) LSBLK_PARTUUID="$val" ;;
            FSTYPE) LSBLK_FSTYPE="$val" ;;
            UUID) LSBLK_UUID="$val" ;;
            LABEL) LSBLK_LABEL="$val" ;;
            MOUNTPOINT) LSBLK_MOUNTPOINT="$val" ;;
        esac
    done
}

# ==========================================
# ЭТАП 1: Проверка окружения и зависимостей
# ==========================================
check_privileges

# Проверка базовых инструментов
check_tool lscpu util-linux
check_tool lspci pciutils
check_tool dmidecode dmidecode
check_tool chage passwd
if ! command -v lastlog2 >/dev/null 2>&1 && ! command -v lastlog >/dev/null 2>&1; then
    echo "Внимание: утилиты 'lastlog2'/'lastlog' не найдены. Рекомендуется установить пакет 'lastlog2'." >&2
fi

# Проверка инструментов подсистемы хранения
check_tool lsblk util-linux
check_tool blockdev util-linux
check_tool blkid util-linux
check_tool findmnt util-linux
check_tool df coreutils
check_tool pvs lvm2

# Создаем временный каталог и каталог для отчета
mkdir -p "$TMP_DIR"
mkdir -p "$(dirname "$REPORT_FILE")"

# ==========================================
# ЭТАП 2: Сбор сырых данных во временные файлы
# ==========================================

# 1. Информация о хосте и режиме запуска
{
    echo "Дата: $(date)"
    echo "Хост: $(hostname)"
    echo "Режим запуска: $RUN_AS_MODE"
} > "$TMP_DIR/host.tmp"

# 2. Текущие пользователи
{ whoami; who; } > "$TMP_DIR/users.tmp"

# 3. Текущий каталог
{ pwd; ls; } > "$TMP_DIR/dir.tmp"

# 4. Ядро и ОС
uname -a > "$TMP_DIR/kernel.tmp"
cat /etc/os-release > "$TMP_DIR/os.tmp"

# 5. Процессор
if command -v lscpu > /dev/null 2>&1; then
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
    } > "$TMP_DIR/cpu.tmp"
else
    echo "lscpu не установлена" > "$TMP_DIR/cpu.tmp"
fi

# 6. Память
grep -E 'MemTotal:' /proc/meminfo > "$TMP_DIR/memory.tmp"

# 7. DMI / BIOS
if command -v dmidecode > /dev/null 2>&1; then
    {
        echo "Плата: $($SUDO_CMD dmidecode -s baseboard-product-name 2>/dev/null || echo 'unknown')"
        echo "BIOS версия: $($SUDO_CMD dmidecode -s bios-version 2>/dev/null || echo 'unknown')"
        echo "BIOS дата: $($SUDO_CMD dmidecode -s bios-release-date 2>/dev/null || echo 'unknown')"
    } > "$TMP_DIR/dmi.tmp"
else
    echo "dmidecode не установлена" > "$TMP_DIR/dmi.tmp"
fi

# 8. PCI
if command -v lspci > /dev/null 2>&1; then
    lspci > "$TMP_DIR/pci.tmp"
else
    echo "lspci не установлена" > "$TMP_DIR/pci.tmp"
fi

# --- РАЗДЕЛЫ БЕЗОПАСНОСТИ ---

# 9. Пользователи (UID == 0 или UID >= 1000)
{
    printf "%-14s %-6s %-25s %-16s %s\n" "Имя" "UID" "Группы" "Смена пароля" "Последний вход"
    echo "---------------------------------------------------------------------------------------------------"
    getent passwd | awk -F: '$3 == 0 || $3 >= 1000 {print $1, $3}' | while read -r u uid; do
        grps=$(id -nG "$u" 2>/dev/null | tr ' ' ',')

        pwd_change=$(LC_ALL=C $SUDO_CMD chage -l "$u" 2>/dev/null | grep -i 'Last password change' | sed -E 's/.*:\s*//')
        [[ -z "$pwd_change" ]] && pwd_change="нет данных"

        last_in=""
        if command -v lastlog2 >/dev/null 2>&1; then
            last_raw=$(lastlog2 -u "$u" 2>/dev/null | tail -n 1)
            if echo "$last_raw" | grep -qiE 'Never|Никогда'; then
                last_in="Никогда"
            elif [[ -n "$last_raw" && "$last_raw" != *"Username"* ]]; then
                last_in=$(echo "$last_raw" | awk '{for(i=4;i<=NF;++i) printf "%s ", $i; print ""}' | sed 's/[ \t]*$//')
            fi
        elif command -v lastlog >/dev/null 2>&1; then
            last_raw=$(lastlog -u "$u" 2>/dev/null | tail -n 1)
            if echo "$last_raw" | grep -qiE 'Never|Никогда'; then
                last_in="Никогда"
            elif [[ -n "$last_raw" ]]; then
                last_in=$(echo "$last_raw" | awk '{print $(NF-4), $(NF-3), $(NF-2), $(NF-1), $NF}')
            fi
        elif command -v lslogins >/dev/null 2>&1; then
            last_in=$(lslogins -u -o USER,LAST-LOGIN --noheadings 2>/dev/null | awk -v user="$u" '$1 == user {print $2}')
        fi
        [[ -z "$last_in" ]] && last_in="нет данных"

        printf "%-14s %-6s %-25s %-16s %s\n" "$u" "$uid" "$grps" "$pwd_change" "$last_in"
    done
} > "$TMP_DIR/sec_users.tmp"

# 10. Параметры sshd
{
    if command -v sshd >/dev/null 2>&1; then
        sshd_t_out=$($SUDO_CMD sshd -T 2>/dev/null)
        params=("permitrootlogin" "port" "logingracetime" "maxauthtries" "passwordauthentication" "pubkeyauthentication")

        printf "%-25s %-15s %s\n" "Параметр" "Значение" "Источник"
        echo "------------------------------------------------------------------------------------"
        for p in "${params[@]}"; do
            val=$(echo "$sshd_t_out" | grep -Ei "^$p\s+" | awk '{print $2}')
            [[ -z "$val" ]] && val="не определено"

            src="По умолчанию"
            for cfg in /etc/ssh/sshd_config /etc/ssh/sshd_config.d/*.conf; do
                [[ -f "$cfg" ]] || continue
                if $SUDO_CMD grep -Esi "^\s*${p}\b" "$cfg" >/dev/null 2>&1; then
                    src="Задан явно в конфигурации ($(basename "$cfg"))"
                    break
                fi
            done
            printf "%-25s %-15s [%s]\n" "$p" "$val" "$src"
        done
    else
        echo "sshd не установлен"
    fi
} > "$TMP_DIR/sec_sshd.tmp"

# 11. Топ-5 процессов по памяти
{
    ps -eo pid,ppid,user,%mem,cmd --sort=-%mem 2>/dev/null | head -n 6
} > "$TMP_DIR/sec_top_procs.tmp"

# 12. Подозрительные учётные записи
{
    suspicious=0
    uid_zero=$(awk -F: '$3 == 0 && $1 != "root" {print $1}' /etc/passwd)
    if [[ -n "$uid_zero" ]]; then
        echo "ВНИМАНИЕ: Обнаружены сторонние пользователи с UID 0:"
        echo "$uid_zero"
        suspicious=1
    fi

    empty_pass=$($SUDO_CMD awk -F: '$2 == "" {print $1}' /etc/shadow 2>/dev/null)
    if [[ -n "$empty_pass" ]]; then
        echo "ВНИМАНИЕ: Обнаружены пользователи с ПУСТЫМ паролем:"
        for u in $empty_pass; do
            echo "  - $u"
        done
        suspicious=1
    fi

    if [[ $suspicious -eq 0 ]]; then
        echo "Подозрительных учётных записей не обнаружено (нет скрытых UID 0 и пустых паролей)."
    fi
} > "$TMP_DIR/sec_suspicious.tmp"

# 13. Файлы с SUID в /usr/bin и /usr/sbin
{
    find /usr/bin /usr/sbin -type f -perm -4000 -exec ls -ld {} + 2>/dev/null | awk '{print $1, $3, $4, $9}'
} > "$TMP_DIR/sec_suid.tmp"

# --- РАЗДЕЛЫ ПОДСИСТЕМЫ ХРАНЕНИЯ (v4) ---

# 14. Физические диски
{
    if command -v lsblk >/dev/null 2>&1; then
        printf "%-24s %-13s %-21s %-24s %s\n" "Устройство" "Объём" "Сектор (Б)" "Секторов" "Модель"
        echo "--------------------------------------------------------------------------------"
        LC_ALL=C lsblk -dn -e7 -P -o NAME,PATH,SIZE,MODEL 2>/dev/null | while IFS= read -r line; do
            [[ -z "$line" ]] && continue
            parse_lsblk_line "$line"
            dev_path="${LSBLK_PATH:-/dev/$LSBLK_NAME}"
            disk_size="${LSBLK_SIZE:-—}"
            disk_model=$(echo "$LSBLK_MODEL" | sed -E 's/^[[:space:]]+|[[:space:]]+$//g')
            [[ -z "$disk_model" ]] && disk_model="—"

            if command -v blockdev >/dev/null 2>&1; then
                sec_size=$(LC_ALL=C $SUDO_CMD blockdev --getss "$dev_path" 2>/dev/null)
                sec_cnt=$(LC_ALL=C $SUDO_CMD blockdev --getsz "$dev_path" 2>/dev/null)
            else
                sec_size=""
                sec_cnt=""
            fi
            [[ -z "$sec_size" ]] && sec_size="—"
            [[ -z "$sec_cnt" ]] && sec_cnt="—"

            printf "%-14s %-8s %-14s %-16s %s\n" "$dev_path" "$disk_size" "$sec_size" "$sec_cnt" "$disk_model"
        done
    else
        echo "lsblk не установлена"
    fi
} > "$TMP_DIR/storage_disks.tmp"

# 15. Разделы (включая диски без разделов со значением «—»)
{
    if command -v lsblk >/dev/null 2>&1; then
        LC_ALL=C lsblk -n -e7 -P -o NAME,PATH,PKNAME,TYPE,SIZE,PTTYPE,PARTUUID 2>/dev/null > "$TMP_DIR/lsblk_parts_raw.tmp"
        declare -A disk_has_part
        declare -A disk_pttype
        declare -A seen_part

        while IFS= read -r line; do
            [[ -z "$line" ]] && continue
            parse_lsblk_line "$line"
            if [[ "$LSBLK_TYPE" == "disk" ]]; then
                disk_pttype["$LSBLK_NAME"]="${LSBLK_PTTYPE:-—}"
            elif [[ "$LSBLK_TYPE" == "part" && -n "$LSBLK_PKNAME" ]]; then
                disk_has_part["$LSBLK_PKNAME"]=1
            fi
        done < "$TMP_DIR/lsblk_parts_raw.tmp"

        printf "%-20s %-16s %-14s %-15s %s\n" "Раздел" "Диск" "Размер" "Таблица" "PARTUUID"
        echo "----------------------------------------------------------------------------------------"

        while IFS= read -r line; do
            [[ -z "$line" ]] && continue
            parse_lsblk_line "$line"
            if [[ "$LSBLK_TYPE" == "part" ]]; then
                part_path="${LSBLK_PATH:-/dev/$LSBLK_NAME}"
                [[ -n "${seen_part[$part_path]}" ]] && continue
                seen_part["$part_path"]=1

                parent_dev="—"
                [[ -n "$LSBLK_PKNAME" ]] && parent_dev="/dev/$LSBLK_PKNAME"
                part_size="${LSBLK_SIZE:-—}"
                pt_type="$LSBLK_PTTYPE"
                if [[ -z "$pt_type" && -n "$LSBLK_PKNAME" ]]; then
                    pt_type="${disk_pttype[$LSBLK_PKNAME]}"
                fi
                if [[ ( -z "$pt_type" || "$pt_type" == "—" ) && -n "$LSBLK_PKNAME" ]] && command -v blkid >/dev/null 2>&1; then
                    pt_type=$(LC_ALL=C $SUDO_CMD blkid -s PTTYPE -o value "/dev/$LSBLK_PKNAME" 2>/dev/null)
                fi
                [[ -z "$pt_type" ]] && pt_type="—"

                part_uuid="$LSBLK_PARTUUID"
                if [[ -z "$part_uuid" ]] && command -v blkid >/dev/null 2>&1; then
                    part_uuid=$(LC_ALL=C $SUDO_CMD blkid -s PARTUUID -o value "$part_path" 2>/dev/null)
                fi
                [[ -z "$part_uuid" ]] && part_uuid="—"

                printf "%-14s %-12s %-8s %-8s %s\n" "$part_path" "$parent_dev" "$part_size" "$pt_type" "$part_uuid"
            elif [[ "$LSBLK_TYPE" == "disk" && -z "${disk_has_part[$LSBLK_NAME]}" ]]; then
                disk_path="${LSBLK_PATH:-/dev/$LSBLK_NAME}"
                [[ -n "${seen_part[$disk_path]}" ]] && continue
                seen_part["$disk_path"]=1
                pt_type="${LSBLK_PTTYPE:-—}"
                printf "%-14s %-12s %-8s %-8s %s\n" "—" "$disk_path" "—" "$pt_type" "—"
            fi
        done < "$TMP_DIR/lsblk_parts_raw.tmp"
    else
        echo "lsblk не установлена"
    fi
} > "$TMP_DIR/storage_parts.tmp"

# 16. Файловые системы
{
    if command -v lsblk >/dev/null 2>&1; then
        LC_ALL=C lsblk -n -e7 -P -o NAME,PATH,TYPE,FSTYPE,UUID,LABEL,MOUNTPOINT 2>/dev/null > "$TMP_DIR/lsblk_fs_raw.tmp"
        LC_ALL=C df -hTP 2>/dev/null > "$TMP_DIR/df_raw.tmp"
        declare -A seen_fs

        printf "%-38s %-17s %-38s %-15s %-14s %-14s %s\n" "Устройство" "Тип ФС" "UUID" "Метка" "Размер" "Занято" "Исп.%"
        echo "-------------------------------------------------------------------------------------------------------------------"

        while IFS= read -r line; do
            [[ -z "$line" ]] && continue
            parse_lsblk_line "$line"

            dev_path="${LSBLK_PATH:-/dev/$LSBLK_NAME}"
            [[ -n "${seen_fs[$dev_path]}" ]] && continue

            fs_type="$LSBLK_FSTYPE"
            fs_uuid="$LSBLK_UUID"
            fs_label="$LSBLK_LABEL"

            if [[ -z "$fs_type" && "$LSBLK_TYPE" != "lvm" ]] && command -v blkid >/dev/null 2>&1; then
                fs_type=$(LC_ALL=C $SUDO_CMD blkid -s TYPE -o value "$dev_path" 2>/dev/null)
            fi
            if [[ -z "$fs_uuid" && -n "$fs_type" ]] && command -v blkid >/dev/null 2>&1; then
                fs_uuid=$(LC_ALL=C $SUDO_CMD blkid -s UUID -o value "$dev_path" 2>/dev/null)
            fi
            if [[ -z "$fs_label" && -n "$fs_type" ]] && command -v blkid >/dev/null 2>&1; then
                fs_label=$(LC_ALL=C $SUDO_CMD blkid -s LABEL -o value "$dev_path" 2>/dev/null)
            fi

            if [[ "$LSBLK_TYPE" == "lvm" && -z "$fs_type" ]]; then
                continue
            fi
            if [[ "$LSBLK_TYPE" == "disk" && -z "$fs_type" ]]; then
                continue
            fi
            seen_fs["$dev_path"]=1

            [[ -z "$fs_type" ]] && fs_type="—"
            [[ -z "$fs_uuid" ]] && fs_uuid="—"
            [[ -z "$fs_label" ]] && fs_label="—"

            df_size="—"
            df_used="—"
            df_pct="—"
            if [[ -n "$LSBLK_MOUNTPOINT" ]]; then
                df_line=$(awk -v mp="$LSBLK_MOUNTPOINT" 'NR>1 && $7 == mp {print $3, $4, $6; exit}' "$TMP_DIR/df_raw.tmp")
                if [[ -n "$df_line" ]]; then
                    read -r df_size df_used df_pct <<< "$df_line"
                fi
            fi

            printf "%-28s %-12s %-38s %-10s %-8s %-8s %s\n" "$dev_path" "$fs_type" "$fs_uuid" "$fs_label" "$df_size" "$df_used" "$df_pct"
        done < "$TMP_DIR/lsblk_fs_raw.tmp"
    else
        echo "lsblk не установлена"
    fi
} > "$TMP_DIR/storage_fs.tmp"

# 17. Точки монтирования и сверка с /etc/fstab
{
    if command -v findmnt >/dev/null 2>&1; then
        printf "%-36s %-37s %-11s %s\n" "Источник" "Точка монтирования" "Тип" "Опции"
        echo "----------------------------------------------------------------------------------------------------"
        LC_ALL=C findmnt -rn -o SOURCE,TARGET,FSTYPE,OPTIONS 2>/dev/null | awk '$1 ~ /^\/dev\//' | while read -r src tgt fst opts; do
            printf "%-28s %-20s %-8s %s\n" "$src" "$tgt" "$fst" "$opts"
        done

        echo ""
        echo "Сверка с /etc/fstab:"
        if [[ -r /etc/fstab ]]; then
            unmounted_cnt=0
            while IFS= read -r fstab_line; do
                clean_line=$(echo "$fstab_line" | sed 's/#.*//; s/^[[:space:]]*//; s/[[:space:]]*$//')
                [[ -z "$clean_line" ]] && continue
                read -r f_spec f_tgt f_type f_opts _ <<< "$clean_line"
                [[ -z "$f_tgt" ]] && continue
                [[ "$f_type" == "swap" || "$f_tgt" == "none" || "$f_tgt" == "swap" ]] && continue

                if ! LC_ALL=C findmnt -rn -M "$f_tgt" >/dev/null 2>&1; then
                    echo "  [НЕ СМОНТИРОВАНО] $f_spec -> $f_tgt ($f_type, $f_opts)"
                    unmounted_cnt=$((unmounted_cnt + 1))
                fi
            done < /etc/fstab
            if [[ $unmounted_cnt -eq 0 ]]; then
                echo "  Все дисковые записи /etc/fstab смонтированы."
            fi
        else
            echo "  Файл /etc/fstab недоступен для чтения."
        fi
    else
        echo "findmnt не установлена"
    fi
} > "$TMP_DIR/storage_mounts.tmp"

# 18. LVM
{
    if command -v pvs >/dev/null 2>&1 && command -v vgs >/dev/null 2>&1 && command -v lvs >/dev/null 2>&1; then
        pvs_raw=$(LC_ALL=C $SUDO_CMD pvs --noheadings --separator '|' -o pv_name,vg_name,pv_fmt,pv_attr,pv_size,pv_free 2>/dev/null | sed 's/^[[:space:]]*//')
        vgs_raw=$(LC_ALL=C $SUDO_CMD vgs --noheadings --separator '|' -o vg_name,pv_count,lv_count,vg_attr,vg_size,vg_free 2>/dev/null | sed 's/^[[:space:]]*//')
        lvs_raw=$(LC_ALL=C $SUDO_CMD lvs -a --noheadings --separator '|' -o lv_name,vg_name,lv_size,lv_attr,segtype,copy_percent,devices 2>/dev/null | sed 's/^[[:space:]]*//')

        if [[ -z "$pvs_raw" && -z "$vgs_raw" && -z "$lvs_raw" ]]; then
            echo "LVM не используется"
        else
            echo "[Физические тома (PV)]"
            if [[ -n "$pvs_raw" ]]; then
                printf "%-16s %-10s %-6s %-6s %-10s %s\n" "PV" "VG" "Fmt" "Attr" "PSize" "PFree"
                echo "$pvs_raw" | awk -F'|' '{
                    for(i=1;i<=6;i++) { gsub(/^[ \t]+|[ \t]+$/, "", $i); if($i=="") $i="—" }
                    printf "%-16s %-10s %-6s %-6s %-10s %s\n", $1, $2, $3, $4, $5, $6
                }'
            else
                echo "Нет физических томов"
            fi

            echo ""
            echo "[Группы томов (VG)]"
            if [[ -n "$vgs_raw" ]]; then
                printf "%-12s %-5s %-5s %-8s %-10s %s\n" "VG" "#PV" "#LV" "Attr" "VSize" "VFree"
                echo "$vgs_raw" | awk -F'|' '{
                    for(i=1;i<=6;i++) { gsub(/^[ \t]+|[ \t]+$/, "", $i); if($i=="") $i="—" }
                    printf "%-12s %-5s %-5s %-8s %-10s %s\n", $1, $2, $3, $4, $5, $6
                }'
            else
                echo "Нет групп томов"
            fi

            echo ""
            echo "[Логические тома (LV)]"
            if [[ -n "$lvs_raw" ]]; then
                printf "%-22s %-10s %-8s %-12s %-13s %-9s %s\n" "LV" "VG" "LSize" "Attr" "Тип" "Cpy%Sync" "Устройства"
                echo "$lvs_raw" | awk -F'|' '{
                    for(i=1;i<=7;i++) { gsub(/^[ \t]+|[ \t]+$/, "", $i); if($i=="") $i="—" }
                    printf "%-22s %-10s %-8s %-12s %-10s %-9s %s\n", $1, $2, $3, $4, $5, $6, $7
                }'
            else
                echo "Нет логических томов"
            fi
        fi
    else
        echo "LVM не используется"
    fi
} > "$TMP_DIR/storage_lvm.tmp"

# ==========================================
# ЭТАП 3: Формирование итогового отчёта
# ==========================================
: > "$REPORT_FILE"

write_section "Информация о хосте" "$TMP_DIR/host.tmp"
write_section "Информация о пользователях" "$TMP_DIR/users.tmp"
write_section "Информация о каталоге" "$TMP_DIR/dir.tmp"
write_section "Ядро и разрядность" "$TMP_DIR/kernel.tmp"
write_section "Версия ОС" "$TMP_DIR/os.tmp"
write_section "Процессор" "$TMP_DIR/cpu.tmp"
write_section "Физическая память" "$TMP_DIR/memory.tmp"
write_section "Материнская плата и BIOS" "$TMP_DIR/dmi.tmp"
write_section "Устройства PCI" "$TMP_DIR/pci.tmp"
write_section "Пользователи" "$TMP_DIR/sec_users.tmp"
write_section "Параметры безопасности sshd" "$TMP_DIR/sec_sshd.tmp"
write_section "Топ-5 процессов по памяти" "$TMP_DIR/sec_top_procs.tmp"
write_section "Проверка подозрительных учётных записей" "$TMP_DIR/sec_suspicious.tmp"
write_section "Файлы с битом SUID (/usr/bin, /usr/sbin)" "$TMP_DIR/sec_suid.tmp"
write_section "Диски" "$TMP_DIR/storage_disks.tmp"
write_section "Разделы" "$TMP_DIR/storage_parts.tmp"
write_section "Файловые системы" "$TMP_DIR/storage_fs.tmp"
write_section "Точки монтирования" "$TMP_DIR/storage_mounts.tmp"
write_section "LVM" "$TMP_DIR/storage_lvm.tmp"

# ==========================================
# ЭТАП 4: Логирование
# ==========================================
log_run

echo "Отчёт успешно сформирован: $REPORT_FILE"
```

#### Сгенерированный отчёт `PASSPORT/inventory.txt` (ВМ с LVM, после Части 6)

```text
=== Информация о хосте ===
Дата: Thu Dec  3 17:47:56 UTC 2026
Хост: debian-vm
Режим запуска: root

=== Информация о пользователях ===
root

=== Информация о каталоге ===
/root/lab_04
PASSPORT
script_passport_v4.sh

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
...
02:00.0 SCSI storage controller: Red Hat, Inc. Virtio 1.0 SCSI (rev 01)
05:00.0 Ethernet controller: Red Hat, Inc. Virtio 1.0 network device (rev 01)

=== Пользователи ===
Имя         UID    Группы              Смена пароля Последний вход
---------------------------------------------------------------------------------------------------
root           0      root                      Nov 10, 2026     Nov 11 06:19:07 +0000 2026
nobody         65534  nogroup                   Oct 14, 2026     Никогда
djun           1000   djun,sudo,users           Nov 10, 2026     Никогда
u1             1001   u1,project                Nov 10, 2026     Никогда
u2             1002   u2,project                Nov 10, 2026     Никогда
u3             1003   u3                        Nov 10, 2026     Никогда
u4             1004   u4,task33                 Nov 10, 2026     Никогда
u5             1005   u5,task33                 Nov 10, 2026     Никогда
u6             1006   u6                        Nov 10, 2026     Никогда
u7             1007   u7                        Nov 10, 2026     Никогда
u8             1008   u8                        Nov 10, 2026     Никогда
u9             1009   u9                        Nov 10, 2026     Никогда
u10            1010   u10                       Nov 10, 2026     Никогда
dvd-1          1011   dvd-1,sudo                Nov 10, 2026     Nov 10 21:10:14 +0000 2026

=== Параметры безопасности sshd ===
Параметр          Значение Источник
------------------------------------------------------------------------------------
permitrootlogin           without-password [Задан явно в конфигурации (sshd_config)]
port                      22              [По умолчанию]
logingracetime            30              [Задан явно в конфигурации (sshd_config)]
maxauthtries              2               [Задан явно в конфигурации (sshd_config)]
passwordauthentication    no              [Задан явно в конфигурации (lab3_security.conf)]
pubkeyauthentication      yes             [Задан явно в конфигурации (lab3_security.conf)]

=== Топ-5 процессов по памяти ===
    PID    PPID USER     %MEM CMD
    428       1 root      2.9 /run/incus_agent/incus-agent
    548       1 root      2.9 /sbin/dmeventd -f
    257       1 root      2.0 /lib/systemd/systemd-journald
      1       0 root      1.4 /sbin/init
    404       1 systemd+  1.3 /lib/systemd/systemd-resolved

=== Проверка подозрительных учётных записей ===
Подозрительных учётных записей не обнаружено (нет скрытых UID 0 и пустых паролей).

=== Файлы с битом SUID (/usr/bin, /usr/sbin) ===
-rwsr-xr-x root root /usr/bin/chfn
-rwsr-xr-x root root /usr/bin/chsh
-rwsr-xr-x root root /usr/bin/gpasswd
-rwsr-xr-x root root /usr/bin/mount
-rwsr-xr-x root root /usr/bin/newgrp
-rwsr-xr-x root root /usr/bin/passwd
-rwsr-xr-x root root /usr/bin/pkexec
-rwsr-xr-x root root /usr/bin/su
-rwsr-xr-x root root /usr/bin/sudo
-rwsr-xr-x root root /usr/bin/umount

=== Диски ===
Устройство     Объём    Сектор (Б)     Секторов         Модель
--------------------------------------------------------------------------------
/dev/sda       10G      512            20971520         QEMU HARDDISK
/dev/sdb       2G       512            4194304          QEMU HARDDISK
/dev/sdc       2G       512            4194304          QEMU HARDDISK
/dev/sdd       2G       512            4194304          QEMU HARDDISK
/dev/sde       2G       512            4194304          QEMU HARDDISK
/dev/sdf       2G       512            4194304          QEMU HARDDISK
/dev/sdg       2G       512            4194304          QEMU HARDDISK
/dev/sdh       2G       512            4194304          QEMU HARDDISK
/dev/sdi       2G       512            4194304          QEMU HARDDISK

=== Разделы ===
Раздел         Диск         Размер   Таблица  PARTUUID
----------------------------------------------------------------------------------------
/dev/sda1      /dev/sda     100M     gpt      aa042a90-b26b-48b7-a7e3-170fcb081f2f
/dev/sda2      /dev/sda     9.9G     gpt      50c69a65-fd66-4c35-a5bc-3a3b8d8b6443
/dev/sdb1      /dev/sdb     2G       gpt      c484960b-528a-8147-b9cf-4eb12d86642d
/dev/sdc1      /dev/sdc     2G       gpt      f8c8b806-c2a4-6441-b3b0-4b7c86666e54
/dev/sdd1      /dev/sdd     2G       gpt      6fd1d0a0-1058-2241-af81-a6ff69f5e0f9
/dev/sde1      /dev/sde     2G       gpt      dbd81d87-0966-674c-b18a-c839c22c2f32
/dev/sdf1      /dev/sdf     2G       gpt      30368613-c98b-204d-ba3d-1a499c0c099d
/dev/sdg1      /dev/sdg     2G       gpt      fd13b0e0-a021-974c-ac49-7b7aafa02e5f
/dev/sdh1      /dev/sdh     2G       gpt      93d34978-4511-6e4f-bf0b-cf41783789af
/dev/sdi1      /dev/sdi     2G       gpt      96aae805-4854-1447-8861-5c05ca097e31

=== Файловые системы ===
Устройство                   Тип ФС       UUID                                   Метка      Размер   Занято   Исп.%
-------------------------------------------------------------------------------------------------------------------
/dev/sda1                    vfat         2CA5-7DD4                              UEFI       99M      12M      12%
/dev/sda2                    ext4         29c4ea8f-c0ea-4874-ac0e-b403a0d4670b   rootfs     9.6G     1.2G     13%
/dev/sdb1                    LVM2_member  zixFoc-rxa0-CTxz-RasY-yK09-4QLd-Hmwcvg —        —      —      —
/dev/mapper/gr01-lv_linear   ext4         52b8c732-08d6-454a-854c-a1f12ddddd58   —        3.9G     32K      1%
/dev/sdc1                    LVM2_member  6Mu3mr-3hsN-xCfJ-OWL9-NOCn-4oUS-2VJ3km —        —      —      —
/dev/sdd1                    LVM2_member  2XcS24-X3Yq-2TML-YUb8-f2Fa-ZIVG-03t3ER —        —      —      —
/dev/mapper/gr02-lv_stripe   ext4         3ee563b5-84fa-4786-a5d8-9e45607c521d   —        3.9G     24K      1%
/dev/sde1                    LVM2_member  sm58kx-1CnS-YBzg-V3ha-cW02-kYEJ-n1l3Kk —        —      —      —
/dev/sdf1                    LVM2_member  XOL5Gz-pfr2-mi11-b0Z4-l4gI-hZQB-0muefS —        —      —      —
/dev/mapper/gr03-lv_mirror   ext4         595392ce-f260-425e-ba31-0a1511f798ff   —        974M     28K      1%
/dev/sdg1                    LVM2_member  3jmJHQ-iBA9-5Ybm-duzk-ffef-wpTh-yfAnIe —        —      —      —
/dev/sdh1                    LVM2_member  6KVxtJ-CPgk-Hh2R-SQ5A-ZfOX-Vb00-sxtJMh —        —      —      —
/dev/sdi1                    ext4         6eb29bec-e786-449b-baba-1dac62f90455   —        —      —      —

=== Точки монтирования ===
Источник                     Точка монтирования   Тип      Опции
----------------------------------------------------------------------------------------------------
/dev/sda2                    /                    ext4     rw,relatime
/dev/mapper/gr01-lv_linear   /mnt/vol1            ext4     rw,relatime
/dev/mapper/gr02-lv_stripe   /mnt/vol2            ext4     rw,relatime,stripe=32
/dev/sda1                    /boot/efi            vfat     rw,relatime,fmask=0022,dmask=0022,codepage=437,iocharset=ascii,shortname=mixed,utf8,errors=remount-ro
/dev/mapper/gr03-lv_mirror   /mnt/vol3            ext4     rw,relatime

Сверка с /etc/fstab:
  Все дисковые записи /etc/fstab смонтированы.

=== LVM ===
[Физические тома (PV)]
PV               VG         Fmt    Attr   PSize      PFree
/dev/sdb1        gr01       lvm2   a--    <2.00g     0
/dev/sdc1        gr01       lvm2   a--    <2.00g     0
/dev/sdd1        gr02       lvm2   a--    <2.00g     0
/dev/sde1        gr02       lvm2   a--    <2.00g     0
/dev/sdf1        gr03       lvm2   a--    <2.00g     1016.00m
/dev/sdg1        gr01       lvm2   a--    <2.00g     <1.99g
/dev/sdh1        gr03       lvm2   a--    <2.00g     1016.00m

[Группы томов (VG)]
VG           #PV   #LV   Attr     VSize      VFree
gr01         3     1     wz--n-   <5.99g     <1.99g
gr02         2     1     wz--n-   3.99g      0
gr03         2     1     wz--n-   3.99g      1.98g

[Логические тома (LV)]
LV                     VG         LSize    Attr         Тип        Cpy%Sync  Устройства
lv_linear              gr01       4.00g    -wi-ao----   linear     —       /dev/sdb1(0)
lv_linear              gr01       4.00g    -wi-ao----   linear     —       /dev/sdc1(0)
lv_linear              gr01       4.00g    -wi-ao----   linear     —       /dev/sdg1(0)
lv_stripe              gr02       3.99g    -wi-ao----   striped    —       /dev/sdd1(0),/dev/sde1(0)
lv_mirror              gr03       1.00g    rwi-aor---   raid1      100.00    lv_mirror_rimage_0(0),lv_mirror_rimage_1(0)
[lv_mirror_rimage_0]   gr03       1.00g    iwi-aor---   linear     —       /dev/sdf1(1)
[lv_mirror_rimage_1]   gr03       1.00g    iwi-aor---   linear     —       /dev/sdh1(1)
[lv_mirror_rmeta_0]    gr03       4.00m    ewi-aor---   linear     —       /dev/sdf1(0)
[lv_mirror_rmeta_1]    gr03       4.00m    ewi-aor---   linear     —       /dev/sdh1(0)
```

#### Сгенерированный отчёт на ВМ без LVM (`debian-vm-nolvm`, клон снимка `before-lab4`)

Предупреждение в `stderr`: `Внимание: утилита 'pvs' не найдена. Рекомендуется установить пакет 'lvm2'.`
Разделы подсистемы хранения:

```text
=== Диски ===
Устройство     Объём    Сектор (Б)     Секторов         Модель
--------------------------------------------------------------------------------
/dev/sda       10G      512            20971520         QEMU HARDDISK

=== Разделы ===
Раздел         Диск         Размер   Таблица  PARTUUID
----------------------------------------------------------------------------------------
/dev/sda1      /dev/sda     100M     gpt      aa042a90-b26b-48b7-a7e3-170fcb081f2f
/dev/sda2      /dev/sda     9.9G     gpt      50c69a65-fd66-4c35-a5bc-3a3b8d8b6443

=== Файловые системы ===
Устройство                   Тип ФС       UUID                                   Метка      Размер   Занято   Исп.%
-------------------------------------------------------------------------------------------------------------------
/dev/sda1                    vfat         2CA5-7DD4                              UEFI       99M      12M      12%
/dev/sda2                    ext4         29c4ea8f-c0ea-4874-ac0e-b403a0d4670b   rootfs     9.6G     1.2G     13%

=== Точки монтирования ===
Источник                     Точка монтирования   Тип      Опции
----------------------------------------------------------------------------------------------------
/dev/sda2                    /                    ext4     rw,relatime
/dev/sda1                    /boot/efi            vfat     rw,relatime,fmask=0022,dmask=0022,codepage=437,iocharset=ascii,shortname=mixed,utf8,errors=remount-ro

Сверка с /etc/fstab:
  Все дисковые записи /etc/fstab смонтированы.

=== LVM ===
LVM не используется
```

#### Проверка запуска без прав root (`u3`) и содержимое лога `PASSPORT/log/report.log`

```text
$ su -s /bin/bash u3 -c "/tmp/test_v4.sh /tmp/u3_inv.txt"
Ошибка: Недостаточно прав для запуска. Пользователь u3 не состоит в группе sudo и не является root.
exit_code=2

$ cat PASSPORT/log/report.log
[2026-12-03 17:47:56] Версия формата отчёта: v4 | Отчёт: PASSPORT/inventory.txt | Запуск от: root (root)
[2026-12-03 17:47:57] Версия формата отчёта: v4 | Отчёт: PASSPORT/inventory.txt | Запуск от: root (root)
```

---

## Ответы на контрольные вопросы и задания

**1. Что такое inode? Какие поля он содержит в ext4?**  
`inode` (индексный дескриптор) — это структура данных файловой системы, которая уникально описывает конкретный объект ФС (обычный файл, каталог, символическую ссылку, FIFO, сокет и т.д.) независимо от его имени. Имя файла хранится не в `inode`, а в записи родительского каталога (`имя -> номер inode`).  
В `ext4` `inode` (стандартный размер 256 байт) содержит следующие поля:
- режим и тип файла (`i_mode` — тип объекта и биты прав доступа `rwx`, SUID/SGID/sticky);
- идентификаторы владельца и группы (`i_uid`, `i_gid`);
- размер файла в байтах (`i_size_lo` / `i_size_high`);
- счётчик жёстких ссылок (`i_links_count`);
- количество выделенных 512-байтовых блоков (`i_blocks_lo`);
- временные метки: `atime` (последний доступ), `mtime` (модификация содержимого), `ctime` (изменение метаданных inode), `crtime` (время создания файла в ext4), `dtime` (время удаления);
- флаги файла (`i_flags`, например `immutable`, `extents`);
- дерево экстентов или указатели на блоки данных (`i_block` — в ext4 используется дерево экстентов для непрерывных диапазонов блоков);
- указатель на расширенные атрибуты (`ACL` / `xattr`) и контрольная сумма `inode`.

**2. В Части 2 вы определили число блоков. Что такое блок в этом случае и чем он отличается от сектора диска?**  
- **Сектор диска** — это минимальная физическая/логическая единица адресации на уровне самого блочного устройства (контроллера диска); в нашей ВМ логический размер сектора равен `512` байтам (`blockdev --getss`).
- **Блок файловой системы** — это логическая единица выделения пространства на уровне драйвера ФС (`ext4`), состоящая из целого числа смежных секторов. В нашей системе размер блока `ext4` равен `4096` байтам (4 КБ = 8 секторов по 512 байт). Поэтому размер файла/свободного места в `tune2fs` измеряется в 4-килобайтных блоках (`2595579` блоков × 4096 Б ≈ 9.9 GiB), тогда как разметка в `fdisk` и `blockdev --getsz` оперирует 512-байтовыми секторами (`4194304` секторов для диска 2 GiB).

**3. Как вы увеличили раздел в Части 3? Какие команды использовали? В чём состояла суть выполненных действий и почему порядок действий важен?**  
Использованы команды:
1. `umount /mnt/disk1` — безопасное отмонтирование ФС;
2. `fdisk /dev/sdb` (`d` -> `n` -> `1` -> первый сектор `2048` -> конец до конца диска -> сохранение сигнатуры `N` -> `w`) — обновление таблицы разделов GPT;
3. `e2fsck -f /dev/sdb1` — принудительная проверка целостности ФС;
4. `resize2fs /dev/sdb1` — расширение самой ФС `ext4` до нового размера раздела;
5. `mount /dev/sdb1 /mnt/disk1` — повторное монтирование.

**Суть действий:** таблица разделов GPT лишь задаёт границы (начальный и конечный сектор) блочного устройства `/dev/sdb1`, не трогая данные внутри него. Расширение таблицы разделов без `resize2fs` оставляет ФС в прежнем размере (1 ГБ), а запуск `resize2fs` до расширения раздела невозможен, так как ФС не может выйти за границы раздела.  
**Почему важен порядок:**
- Сначала увеличивается **раздел**, причём **начальный сектор (`2048`) обязан совпадать со старым**, иначе суперблок ФС и все смещения окажутся сдвинутыми, что приведёт к потере данных;
- Затем выполняется `e2fsck -f` для гарантии отсутствия ошибок метаданных перед изменением структур ФС;
- И только после этого `resize2fs` достраивает новые группы блоков до конца расширенного раздела.

**4. Почему лучше указывать в `/etc/fstab` UUID или имя LVM-тома, а не `/dev/sdX`? Для чего нужна опция `nofail`?**  
Имена вида `/dev/sda`, `/dev/sdb` присваиваются ядром динамически в порядке обнаружения устройств при загрузке. При добавлении, удалении или переключении дисков на другой порт буквы сдвигаются — это наглядно произошло в ходе работы, когда `disk1` сменил имя с `/dev/sdb` на `/dev/sdi`, а `d7` в Части 6 сменил `/dev/sdh` на `/dev/sdg`.  
- **UUID** файловой системы записан в её суперблоке и не зависит от порядка дисков;
- **Имя LVM-тома** (`/dev/mapper/gr01-lv_linear`) формируется по метаданным VG/LV и UUID физических томов независимо от того, какие `/dev/sdX` им соответствуют.  
Опция **`nofail`** указывает `systemd` и `mount -a`, что отсутствие или сбой монтирования данного устройства не является критической ошибкой загрузки: система не уйдёт в аварийный режим (`emergency mode`) и продолжит старт ОС.

**5. Чем различаются линейный, чередующийся и зеркальный тома? Для каждого укажите, что произойдёт при отказе одного диска.**  
- **Линейный (`linear`):** логические экстенты последовательно заполняют сначала первый PV, затем второй и т.д.; полезный объём равен сумме объёмов PV. *При отказе одного диска:* часть тома, лежавшая на отказавшем PV, теряется, что в случае единой ФС `ext4` обычно делает всю ФС неработоспособной (часть метаданных/каталогов/данных недоступна), хотя уцелевшие блоки на других PV теоретически можно пытаться читать.
- **Чередующийся (`striped`, RAID 0):** данные разбиваются на полосы (в работе `-I 64` КБ) и записываются поочерёдно на все PV (`-i 2`); скорость чтения/записи возрастает, объём равен сумме (точнее, `N × min_size`). *При отказе одного диска:* том разрушается полностью — каждый файл «прорезан» по всем полосам, без одного диска данные невосстановимы.
- **Зеркальный (`raid1`, `-m 1`):** каждый блок дублируется на оба PV одновременно; полезный объём равен объёму одного зеркала (50 % от суммарного). *При отказе одного диска:* данные полностью сохраняются на уцелевшем диске; после активации в режиме `degraded` том доступен, а избыточность можно восстановить заменой диска и `lvconvert --repair`.

**6. Предположим, вы хотите расширить том `lv_stripe` из Части 4 ещё одним диском с единственным разделом. Получится ли это? Почему нет и что для этого нужно?**  
Нет, не получится. Том `lv_stripe` создан с 2 полосами (`-i 2`), поэтому каждый новый сегмент чередования должен распределять данные равномерно по 2 (или кратному числу) физическим томам. Добавив в `gr02` только **один** диск, нельзя выделить ещё один чередующийся (`striped`) сегмент шириной в 2 полосы (у нового диска нет пары для чередования).  
*Что нужно:* добавить в группу томов `gr02` **два** новых PV (по числу полос `-i 2`, или в целом число PV, равное числу полос) и затем выполнить `lvextend`. (Либо, как вариант, при расширении явно добавлять линейный сегмент на один диск, но тогда теряется свойство чередования для новой области, и стандартный `lvextend` для striped-тома по умолчанию откажет из-за нехватки PV под 2 полосы.)

**7. Почему при расширении тома в Части 4 не потребовалось размонтировать ФС, а при изменении раздела в Части 3 потребовалось (для безопасной работы)?**  
- В **Части 4** расширение происходило на уровне Device Mapper / LVM (`lvextend -r`): ядро динамически добавляет новые логические экстенты в конец блочного устройства `/dev/mapper/gr01-lv_linear` без переразметки таблицы разделов и без сдвига начала устройства. Драйвер `ext4` поддерживает онлайн-увеличение (`online resize`) при неизменном начале ФС.
- В **Части 3** требовалось удалить и заново создать запись в таблице разделов GPT через `fdisk`. При работе с таблицей разделов смонтированного диска ядро не всегда может перечитать изменённую таблицу разделов (`BLKRRPART` часто возвращает `EBUSY`, пока раздел занят), а ошибка в начальном секторе или активная запись в момент переразметки грозит повреждением смонтированной ФС. Поэтому для безопасной переразметки диска в `fdisk` раздел предварительно размонтируют.

**8. Вы создали снапшот в 1 ГБ для тома большего объёма, и его хватило. Почему? Что произойдёт, если снапшот заполнится?**  
Снапшот LVM работает по механизму **Copy-on-Write (CoW)**: при создании он не копирует содержимое 4-гигабайтного `lv_linear`, а лишь хранит ссылки на исходные блоки. Пространство снапшота расходуется только тогда, когда на исходном томе изменяются или перезаписываются блоки — перед перезаписью старая версия блока копируется в область снапшота. Пока суммарный объём изменённых после создания снапшота блоков меньше 1 ГБ (в нашем эксперименте `Data%` составил всего `0.01 %`), размера снапшота достаточно.  
Если область изменений снапшота заполнится на 100 %, снапшот становится **недействительным (invalid)**, автоматически отключается LVM и при попытке чтения возвращает ошибки ввода-вывода — такой снапшот остаётся только удалить (`lvremove`).

**9. Отличались ли файлы в снапшоте и в оригинале в Части 6? Почему?**  
Да, отличались: в смонтированном снапшоте `/mnt/snap/live.txt` содержалось **3 строки** (до `17:45:03`), а в оригинале `/mnt/vol1/live.txt` — **5 строк** (до `17:45:09`).  
Потому что снапшот зафиксировал согласованное состояние тома ровно на момент выполнения `lvcreate -s` (`17:45:03`). Последующие дозаписи в оригинал изменили блоки в `lv_linear`, а механизм Copy-on-Write сохранил исходные версии этих блоков для чтения через `/mnt/snap`, изолировав резервную копию от текущих изменений.

**10. Почему зеркало (`raid1`) не заменяет резервное копирование?**  
Зеркало защищает только от **аппаратного отказа одного накопителя**. Любые логические ошибки — случайное удаление файла (`rm`), перезапись данных, ошибка в приложении/скрипте, повреждение ФС или действие программы-шифровальщика — мгновенно и синхронно реплицируются на все зеркальные копии диска. В отличие от этого, резервная копия (особенно версионированная и хранящаяся отдельно/офлайн) позволяет вернуться к состоянию данных на прошлый момент времени.

**11. Как ваш скрипт определяет, что в системе нет LVM? Как он поведёт себя без прав `root`?**  
- **Определение отсутствия LVM:** в секции `LVM` скрипт сначала проверяет наличие утилит `pvs`, `vgs`, `lvs` (`command -v ...`). Если хотя бы одной из них нет (как на ВМ без установленного пакета `lvm2`), или если при наличии утилит все три вывода (`pvs`, `vgs`, `lvs` с `--noheadings`) пусты, скрипт не генерирует ошибку, а записывает в раздел строку `LVM не используется`.
- **Поведение без прав `root`:** в начале работы вызывается функция `check_privileges`. Если `EUID != 0` и текущий пользователь не состоит в группе `sudo`/`wheel` (проверено на пользователе `u3`), скрипт вызывает `die` с сообщением `Ошибка: Недостаточно прав для запуска...` и завершается с кодом возврата `2`. Если пользователь состоит в `sudo`, скрипт запрашивает подтверждение прав через `sudo -v` и выполняет привилегированные команды (`blockdev`, `blkid`, `pvs`, `vgs`, `lvs`, `chage`, `sshd -T`) через `$SUDO_CMD`.

**12. Чем LVM отличается от программного RAID `mdadm`? В каких случаях вы выберете каждый из них?**  
- **`mdadm` (Linux Software RAID)** работает на уровне блочных устройств (дисков/разделов), специализируется на отказоустойчивости и производительности массивов (RAID 0, 1, 5, 6, 10), поддерживает гибкую замену/пересборку массивов, spare-диски (`hot spare`), контрольные суммы/scrubbing (`check`) и не привязан к логическому разбиению пространства на множество динамических томов (хотя партиционирование поверх md возможно).
- **LVM** — это менеджер логических томов, абстрагирующий пулы места (VG) и гибкое выделение/перенос/расширение томов (LV) на лету, снапшоты CoW и thin provisioning. Хотя современный LVM умеет создавать `raid1`/`raid5`/`raid10` поверх `dm-raid`, его главная сила — гибкое управление пространством.
- **Выбор на практике:**
  - `mdadm` — когда приоритет — чистый классический программный RAID с развитым мониторингом (`mdadm --monitor`), hot-spare, RAID5/6/10 или для корневого/загрузочного раздела, либо как надёжный нижний слой (PV для LVM создаётся поверх `/dev/md0`);
  - `LVM` — когда требуется гибко менять размеры разделов без простоев, делать CoW-снапшоты перед обновлениями/бэкапами, объединять разнородные диски в общий пул; оптимальная промышленная связка — `mdadm` снизу для избыточности и `LVM` сверху для гибкости.
