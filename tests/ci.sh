set -eu
lua5.1 tests/checks.lua . tests action-items
lua5.1 tests/checks.lua . tests loot-events
lua5.1 tests/auction-location.lua .
for test in checks supply-checks future-bank-checks pet-food-checks food-buff-checks; do lua5.1 "tests/$test.lua" .; done

lua5.1 tests/spare-bank-bags.lua .

lua5.1 tests/bank-plan.lua .

lua5.1 tests/liquidation.lua .
lua5.1 tests/allocator.lua .
lua5.1 tests/allocator-host.lua .
lua5.1 tests/manual-badges.lua .
lua5.1 tests/bank-overrides.lua .
