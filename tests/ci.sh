set -eu
for test in checks supply-checks future-bank-checks pet-food-checks food-buff-checks; do lua5.1 "tests/$test.lua" .; done

lua5.1 tests/spare-bank-bags.lua .

lua5.1 tests/bank-plan.lua .
