package com.richreach.recommendation.dto;

import io.swagger.v3.oas.annotations.media.Schema;
import java.util.List;

/** 결제 전 자연어 추천 질문. 이력은 최근 10개만 보내며 서버에 저장하지 않는다. */
public record RecommendationChatRequest(String message, List<Turn> history, String confirmedCategory,
                                        Boolean inStoreDirect) {
    public RecommendationChatRequest(String message, List<Turn> history, String confirmedCategory) {
        this(message, history, confirmedCategory, null);
    }

    // 월간 플랜 챗에도 Turn이 있어서 스펙 이름을 분리한다.
    @Schema(name = "RecommendationChatTurn", description = "대화 한 번. role은 user 또는 assistant")
    public record Turn(String role, String content) {
    }
}
