import sys
from urllib.request import urlopen
from urllib.error import HTTPError

if len(sys.argv) != 2:
    print("Usage: python3 health_check.py <url>")
    sys.exit(2)

url = sys.argv[1]

try:
    response = urlopen(url, timeout=5)
    status = response.status
except HTTPError as error:
    status = error.code
except Exception as error:
    print(f"{url} is DOWN - could not connect: {error}")
    sys.exit(1)

if 200 <= status < 300:
    print(f"{url} is UP - status code {status}")
else:
    print(f"{url} is DOWN - status code {status}")
    sys.exit(1)