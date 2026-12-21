#!/usr/bin/env bash
# Wspólny test serwera DNS po wdrożeniu (TEST i PROD, wdrożenie z potoku i ręczne).
# Kryteria: rekordy A, rekord PTR oraz numer seryjny SOA zgodny z obrazem.
#
# Wymagane zmienne środowiskowe:
#   DNS_IP - adres serwera, który testujemy (zmienna środowiska GitHub: Testowe / Produkcyjne)
#   OBRAZ  - nazwa obrazu w Docker Hub
#   TAG    - unikalny tag wdrożonego obrazu
set -euo pipefail
: "${DNS_IP:?Ustaw zmienna DNS_IP}"
: "${OBRAZ:?Ustaw zmienna OBRAZ}"
: "${TAG:?Ustaw zmienna TAG}"

OBRAZ_PELNY="${OBRAZ}:${TAG}"
BLAD=0

# dig uruchamiany z obrazu w sieci hosta, więc pytamy dokładnie opublikowany port serwera
zapytaj() {
  docker run --rm --network host --entrypoint dig "$OBRAZ_PELNY" "@${DNS_IP}" +short +time=3 +tries=3 "$@"
}

sprawdz() { # opis, oczekiwane, otrzymane
  if [ "$2" = "$3" ]; then
    echo "OK    $1: $3"
  else
    echo "BLAD  $1: oczekiwano '$2', otrzymano '$3'"
    BLAD=1
  fi
}

# Rekordy A (adres PROD dla ns1 i www, adres TEST dla www-test)
sprawdz "A ns1.nachlik.lan"      "192.168.60.14" "$(zapytaj ns1.nachlik.lan A)"
sprawdz "A www.nachlik.lan"      "192.168.60.14" "$(zapytaj www.nachlik.lan A)"
sprawdz "A www-test.nachlik.lan" "192.168.60.13" "$(zapytaj www-test.nachlik.lan A)"

# Rekord PTR (nazwa kanoniczna serwera)
sprawdz "PTR 192.168.60.14" "prod.nachlik.lan." "$(zapytaj -x 192.168.60.14)"
sprawdz "PTR 192.168.60.13" "test.nachlik.lan." "$(zapytaj -x 192.168.60.13)"

# Numer seryjny SOA: serwer ma odpowiadać numerem z pliku strefy w wdrożonym obrazie
oczekiwany=$(docker run --rm --entrypoint named-checkzone "$OBRAZ_PELNY" nachlik.lan /etc/bind/db.nachlik.lan \
  | sed -n 's/.*loaded serial \([0-9]*\).*/\1/p')
otrzymany=$(zapytaj nachlik.lan SOA | awk '{print $3}')
sprawdz "SOA nachlik.lan (numer seryjny)" "$oczekiwany" "$otrzymany"

if [ "$BLAD" -ne 0 ]; then
  echo "Test po wdrożeniu NIE przeszedł."
  exit 1
fi
echo "Test po wdrożeniu zakończony sukcesem (serwer $DNS_IP, obraz $OBRAZ_PELNY)."
