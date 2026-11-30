package com.richreach.card.service;

import static org.assertj.core.api.Assertions.assertThat;
import static org.mockito.ArgumentMatchers.*;
import static org.mockito.Mockito.*;

import com.richreach.card.dto.CardEvidenceResponse.Status;
import com.richreach.card.entity.CardProduct;
import com.richreach.card.repository.CardProductRepository;
import com.richreach.global.openai.OpenAiResponsesClient;
import java.time.LocalDate;
import java.util.List;
import java.util.Optional;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.params.ParameterizedTest;
import org.junit.jupiter.params.provider.CsvSource;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.jdbc.core.RowMapper;
import tools.jackson.databind.json.JsonMapper;

class CardEvidenceRegressionTest {
    @Test
    void naturalKoreanMerchantQuestionFindsItsSource() {
        var sources = List.of(new CardEvidenceService.Source("s1", "https://issuer.example/card",
            "스타벅스 이용 시 15% 할인. 월 할인한도 5천원."));
        assertThat(CardEvidenceService.rank(sources, "스타벅스에서는 얼마나 할인되나요?"))
            .isNotEmpty();
    }

    @ParameterizedTest
    @CsvSource({"5,SOURCE_FOUND", "15,ANSWERED"})
    void percentageMustMatchTheWholeNumberNotItsSuffix(int rate, String status) {
        var cards = mock(CardProductRepository.class);
        var jdbc = mock(JdbcTemplate.class);
        var ai = mock(OpenAiResponsesClient.class);
        var card = mock(CardProduct.class);
        when(cards.findById(5L)).thenReturn(Optional.of(card));
        when(card.getIssuerCode()).thenReturn("nh");
        when(card.getCardId()).thenReturn("test");
        when(card.getCardName()).thenReturn("테스트카드");
        when(card.getSourceSnapshotDate()).thenReturn(LocalDate.of(2026, 11, 28));
        doReturn(List.of(new CardEvidenceService.Source("s1", "https://issuer.example/card",
            "카페 이용 시 15% 할인"))).when(jdbc)
            .query(anyString(), any(RowMapper.class), eq("nh"), eq("test"));
        when(ai.generateJson(anyString(), anyString(), any(), anyString(), any(), anyInt()))
            .thenReturn(JsonMapper.builder().build().readTree("""
                {"status":"ANSWERED","answer":"[2026-11-28] 카페 %d%% 할인입니다.","citationIds":["s1#0001"]}
                """.formatted(rate)));
        var result = new CardEvidenceService(cards, jdbc, ai, JsonMapper.builder().build())
            .explain(5, "카페 할인");
        assertThat(result.status()).isEqualTo(Status.valueOf(status));
    }
}
