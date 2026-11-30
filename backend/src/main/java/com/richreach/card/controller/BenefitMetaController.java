package com.richreach.card.controller;

import com.richreach.card.dto.BenefitMetaResponse;
import com.richreach.card.service.BenefitMetaService;
import com.richreach.global.response.ApiResponse;
import lombok.RequiredArgsConstructor;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RestController;

/** 혜택 데이터 정보 API. 로그인이 필요하다. */
@RestController
@RequestMapping("/api/benefits")
@RequiredArgsConstructor
public class BenefitMetaController {

    private final BenefitMetaService service;

    /** 설정 화면의 "혜택 계산 기준"에 보여줄 혜택 데이터 기준일. 표시 형식(yyyy.MM.)은 앱이 만든다. */
    @GetMapping("/meta")
    public ApiResponse<BenefitMetaResponse> meta() {
        return ApiResponse.ok(service.get());
    }

}
