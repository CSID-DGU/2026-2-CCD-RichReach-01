package com.richreach.transaction.controller;

import com.richreach.global.response.ApiResponse;
import com.richreach.global.security.AuthenticatedUser;
import com.richreach.transaction.dto.DemoPaymentRequest;
import com.richreach.transaction.dto.TransactionResponse;
import com.richreach.transaction.service.DemoPaymentService;
import io.swagger.v3.oas.annotations.Operation;
import jakarta.validation.Valid;
import lombok.RequiredArgsConstructor;
import org.springframework.boot.autoconfigure.condition.ConditionalOnProperty;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RestController;

/** 시연용 결제 API. {@code richreach.demo-payment.enabled}가 켜진 서버에만 있다. 로그인이 필요하다. */
@RestController
@RequestMapping("/api/transactions")
@RequiredArgsConstructor
@ConditionalOnProperty(name = "richreach.demo-payment.enabled", havingValue = "true")
public class DemoPaymentController {

    private final DemoPaymentService service;

    /**
     * 시연용 결제 한 건을 거래로 저장하고 이번 달 플랜을 다시 계산한다. 응답은 거래 상세와 같다. 내 보유카드가 아니거나 금액이 0
     * 이하이거나 업종 코드가 틀리면 400({@code COMMON-400})이다.
     */
    @Operation(summary = "시연용 결제 한 건 저장", description = "richreach.demo-payment.enabled(DEMO_PAYMENT_ENABLED)가 켜진 서버에만 있는 시연용 API다. "
        + "운영 서버에는 없다. 거래로 저장하고 이번 달 플랜을 다시 계산한다.")
    @PostMapping("/demo")
    public ApiResponse<TransactionResponse> pay(@AuthenticationPrincipal AuthenticatedUser user,
                                                @Valid @RequestBody DemoPaymentRequest request) {
        return ApiResponse.ok(service.pay(user.userId(), request));
    }

}
