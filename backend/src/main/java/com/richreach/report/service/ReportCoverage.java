package com.richreach.report.service;

import com.richreach.benefit.config.BenefitProperties;
import com.richreach.benefit.service.BenefitRuleSupport;
import com.richreach.card.service.BenefitRuleQueryService;
import com.richreach.report.dto.ReportCard;
import com.richreach.report.dto.ReportInput;
import java.util.Set;
import java.util.stream.Collectors;
import lombok.RequiredArgsConstructor;
import org.springframework.stereotype.Component;
import org.springframework.transaction.annotation.Transactional;

/**
 * 혜택을 계산할 수 있는 카드를 가린다. 계산기가 쓸 수 있는 규칙이 하나도 없는 카드의 혜택은 0원이 아니라 알 수 없음이다.
 * 규칙이 있는데 업종이나 전월실적이 맞지 않아 받지 못한 것은 확인된 0원이다. 카드 단위 판단이라, 규칙이 있는 카드의 다른 업종에
 * 확인 전 혜택이 있는지는 알 수 없다.
 */
@Component
@RequiredArgsConstructor
public class ReportCoverage {

    private final BenefitRuleQueryService rules;
    private final BenefitProperties properties;

    @Transactional(readOnly = true)
    public Set<Long> calculableCardIds(ReportInput input) {
        boolean readyOnly = properties.ruleSelection() == BenefitProperties.RuleSelection.READY_ONLY;
        return input.cards().stream()
            .filter(card -> rules.findForCalculation(card.cardProductId()).stream()
                .anyMatch(rule -> (!readyOnly || rule.ruleEngineReady()) && BenefitRuleSupport.usableForPurchases(rule)))
            .map(ReportCard::cardId)
            .collect(Collectors.toSet());
    }

}
