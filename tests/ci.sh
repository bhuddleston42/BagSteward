set -eu
for test in checks supply-checks future-bank-checks pet-food-checks; do lua5.1 "tests/$test.lua" .; done
