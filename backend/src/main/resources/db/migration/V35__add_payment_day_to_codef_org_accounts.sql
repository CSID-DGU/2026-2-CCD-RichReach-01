-- 결제일(매월 몇 일). 청구내역의 결제예정일에서 '일'만 저장한다. 청구 금액, 결제계좌, 이용 내역은 저장하지 않는다. (#426)
ALTER TABLE codef_org_accounts
    ADD COLUMN payment_day INT NULL COMMENT '결제일(1~31). 모르면 NULL' AFTER login_id_masked,
    ADD COLUMN payment_day_checked_at DATETIME NULL COMMENT '청구내역을 마지막으로 조회한 시각' AFTER payment_day;
