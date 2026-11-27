set -eu
for test in checks supply-checks future-bank-checks; do lua5.1 "tests/$test.lua" .; done
