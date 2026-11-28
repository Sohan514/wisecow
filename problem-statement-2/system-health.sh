#!/bin/bash

CPU_LIMIT=80
MEM_LIMIT=80
DISK_LIMIT=80
PROC_LIMIT=300

# The below commands will show CPU vmstat 
cpu_idle=$(vmstat 1 2 | tail -1 | awk '{print $15}')
cpu=$((100 - cpu_idle))

# The below command will show total memory used
mem=$(free | awk '/Mem:/ {print int($3 / $2 * 100)}')

# The below command will show disk usage of the root partition
disk=$(df / | awk 'NR==2 {print $5}' | tr -d '%')

# The below command will show number of running processes
procs=$(ps -e --no-headers | wc -l)

echo "CPU: $cpu%  Memory: $mem%  Disk: $disk%  Processes: $procs"

alert=0

if [ "$cpu" -gt "$CPU_LIMIT" ]; then
    echo "ALERT: CPU usage is above $CPU_LIMIT%"
    alert=1
fi

if [ "$mem" -gt "$MEM_LIMIT" ]; then
    echo "ALERT: Memory usage is above $MEM_LIMIT%"
    alert=1
fi

if [ "$disk" -gt "$DISK_LIMIT" ]; then
    echo "ALERT: Disk usage is above $DISK_LIMIT%"
    alert=1
fi

if [ "$procs" -gt "$PROC_LIMIT" ]; then
    echo "ALERT: Too many processes (limit $PROC_LIMIT)"
    alert=1
fi

if [ "$alert" -eq 0 ]; then
    echo "System is healthy"
fi

exit $alert