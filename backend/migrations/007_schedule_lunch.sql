-- TiDB v2 only. Apply once before deploying the lunch-aware API.
-- NULL means no lunch configured. Existing schedule rows remain unchanged.
ALTER TABLE branch_schedule_days ADD COLUMN lunch_periods JSON NULL;
