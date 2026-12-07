package com.richreach.recommendation.controller;

import com.richreach.global.response.ApiResponse;
import com.richreach.global.security.AuthenticatedUser;
import com.richreach.recommendation.dto.ManualRecommendationRequest;
import com.richreach.recommendation.dto.ManualRecommendationResponse;
import com.richreach.recommendation.dto.RecommendationChatRequest;
import com.richreach.recommendation.dto.RecommendationChatResponse;
import com.richreach.recommendation.service.ManualRecommendationService;
import com.richreach.recommendation.service.RecommendationChatService;
import io.swagger.v3.oas.annotations.Operation;
import io.swagger.v3.oas.annotations.tags.Tag;
import lombok.RequiredArgsConstructor;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RestController;

/** 결제 전 카드 추천 API. 로그인이 필요하다. */
@Tag(name = "카드 추천", description = "결제 전 카드 추천. 읽기 전용이라 거래나 월간 플랜을 바꾸지 않는다. 로그인이 필요하다.")
@RestController
@RequestMapping("/api/recommendations")
@RequiredArgsConstructor
public class RecommendationController {

    private final ManualRecommendationService manualService;
    private final RecommendationChatService chatService;

    /**
     * 금액과 업종을 직접 골라 "이번 결제를 어느 카드로 하면 유리한가"를 묻는다. 분석 대상으로 고른 보유카드끼리 이번 결제 1건으로
     * 늘어나는 혜택을 비교한다. 카드, 금액, 순위는 서버가 계산하고 아무것도 저장하지 않는다. (거래 승인이나 플랜 재계산도 일으키지
     * 않는다)
     * <ul>
     *   <li>{@code type=CARD}: 늘어나는 혜택이 양수인 카드가 있다. {@code card}가 가장 유리한 카드이고 {@code alternatives}가 그
     *       다음 카드다.</li>
     *   <li>{@code type=TEXT}: 현재 확인된 혜택 규칙으로는 추가 혜택을 확인하지 못했다. (카드에 혜택이 없다는 뜻이 아니다)</li>
     *   <li>400 {@code RECOMMEND-001}: 업종이 없거나 지원하지 않는 값, 금액이 1~100,000,000원이 아님, 또는 분석 대상으로 고른 카드가
     *       없음</li>
     * </ul>
     */
    @Operation(summary = "금액과 업종을 직접 골라 카드 추천(수동 입력)",
        description = "분석 대상으로 고른 보유카드끼리 이번 결제 1건으로 늘어나는 혜택을 비교한다. 카드, 금액, 순위는 서버가 계산하고 "
            + "아무것도 저장하지 않는다. 가맹점이 지정된 혜택(대형마트 등)은 가맹점명(merchantName)이 규칙의 이름과 정확히 같을 때 "
            + "계산하고, 오프라인 직접결제 조건이 있는 혜택은 inStoreDirect가 true일 때만 계산한다. "
            + "type=CARD: 늘어나는 혜택이 양수인 카드가 있음(card가 가장 유리한 카드, alternatives가 다음 카드). "
            + "type=RANGE: 금액을 보내지 않아 금액 구간별 추천. type=TEXT: 확인된 규칙으로는 추가 혜택을 확인하지 못함(혜택이 없다는 뜻이 아님). "
            + "오류: 400 RECOMMEND-001(업종이 없거나 지원하지 않는 값, 금액이 1~100,000,000원이 아님, 분석 대상 카드 없음).")
    @PostMapping("/manual")
    public ApiResponse<ManualRecommendationResponse> manual(@AuthenticationPrincipal AuthenticatedUser user,
                                                            @RequestBody ManualRecommendationRequest request) {
        return ApiResponse.ok(manualService.recommend(user.userId(), request));
    }

    /** 자연어 질문을 해석한 뒤 검증된 금액·업종으로 기존 수동 추천을 실행한다. 저장은 하지 않는다. */
    @Operation(summary = "자연어 질문으로 카드 추천",
        description = "자연어 질문을 해석한 뒤 검증된 금액·업종으로 수동 추천을 실행한다. 저장은 하지 않는다. "
            + "history는 최근 10개만 보내며 서버에 저장하지 않는다.")
    @PostMapping("/chat")
    public ApiResponse<RecommendationChatResponse> chat(@AuthenticationPrincipal AuthenticatedUser user,
                                                         @RequestBody RecommendationChatRequest request) {
        return ApiResponse.ok(chatService.recommend(user.userId(), request));
    }

}
