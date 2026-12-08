package com.richreach.plan.service;

import static org.assertj.core.api.Assertions.assertThat;

import com.richreach.plan.optimizer.PlanStrategyInput.CardInput;
import java.util.List;
import org.junit.jupiter.api.Test;

/** 직전 달 거래가 없는 업종의 예상 소비를 둘 카드를 고르는 기준. */
class PrimaryCardSelectionTest {

    @Test
    void picksTheCardUsedMostLastMonth() {
        assertThat(PlanInputAssembler.primaryCardId(List.of(
            new CardInput(11, 101, 100_000), new CardInput(22, 202, 300_000), new CardInput(33, 303, 0))))
            .isEqualTo(22L);
    }

    @Test
    void prefersTheLowerCardIdOnATie() {
        assertThat(PlanInputAssembler.primaryCardId(List.of(
            new CardInput(22, 202, 100_000), new CardInput(11, 101, 100_000)))).isEqualTo(11L);
    }

    @Test
    void decidesNothingWhenNoCardWasUsedLastMonth() {
        assertThat(PlanInputAssembler.primaryCardId(List.of(
            new CardInput(11, 101, 0), new CardInput(22, 202, 0)))).isNull();
    }
}
