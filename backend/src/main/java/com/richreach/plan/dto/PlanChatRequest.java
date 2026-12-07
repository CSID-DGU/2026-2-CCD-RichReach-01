package com.richreach.plan.dto;

import io.swagger.v3.oas.annotations.media.Schema;
import java.util.List;

/** 사용자가 확인 중인 예산 초안과 대화. 서버는 이 요청만으로 플랜을 저장하지 않는다. */
public record PlanChatRequest(String message, PlanCreateRequest currentPlan,
                              String currentPreference, List<Turn> history) {

    // 카드 추천 챗에도 Turn이 있어서 스펙 이름을 분리한다.
    @Schema(name = "PlanChatTurn", description = "대화 한 번. role은 user 또는 assistant")
    public record Turn(String role, String content) {
    }
}
