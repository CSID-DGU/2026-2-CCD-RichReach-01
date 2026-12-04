package com.richreach.report.habit;

import com.richreach.report.dto.AssignmentResult;
import com.richreach.report.dto.ReportInput;
import com.richreach.report.service.ActualBenefitCalculator;
import lombok.RequiredArgsConstructor;
import org.springframework.stereotype.Component;

/** 기존 방식 B: 같은 거래를 실제 사용 카드에 둔 혜택. 명세상 A와 같은 계산 기준이다. */
@Component
@RequiredArgsConstructor
public class HabitBenefitCalculator {
    private final ActualBenefitCalculator actual;

    public AssignmentResult calculate(ReportInput input) {
        return actual.calculate(input);
    }
}
