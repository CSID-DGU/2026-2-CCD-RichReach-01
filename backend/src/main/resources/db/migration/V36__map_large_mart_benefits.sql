-- KB 굿데이올림 등에서 쓰는 대형마트 혜택 코드를 기존 11개 업종에 연결한다.
-- 새 카드나 혜택 규칙을 자동 승인하지 않는다.
INSERT INTO benefit_category_mappings (category_code, ui_category, all_merchants, note)
VALUES ('LARGE_MART', 'CONVENIENCE_STORE', FALSE, '대형마트 가맹점 지정 혜택')
ON DUPLICATE KEY UPDATE ui_category = 'CONVENIENCE_STORE';
