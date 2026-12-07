package com.richreach.global.config;

import static org.hamcrest.Matchers.hasItem;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

import com.richreach.TestcontainersConfiguration;
import java.security.SecureRandom;
import java.util.Base64;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.boot.webmvc.test.autoconfigure.AutoConfigureMockMvc;
import org.springframework.context.annotation.Import;
import org.springframework.test.context.ActiveProfiles;
import org.springframework.test.context.DynamicPropertyRegistry;
import org.springframework.test.context.DynamicPropertySource;
import org.springframework.test.web.servlet.MockMvc;

/** 실제로 만들어지는 API 문서(/v3/api-docs)에 토큰 입력 버튼 설정이 반영되는지 확인한다. 문서는 로그인 없이 열린다. */
@ActiveProfiles("test")
@Import(TestcontainersConfiguration.class)
@SpringBootTest
@AutoConfigureMockMvc
class SwaggerApiDocsTest {

    /** ConnectedIdConverter가 요구하는 app.encryption.key를 레포에 값으로 남기지 않고 실행 시마다 생성한다. */
    @DynamicPropertySource
    static void encryptionKey(DynamicPropertyRegistry registry) {
        byte[] key = new byte[32];
        new SecureRandom().nextBytes(key);
        registry.add("app.encryption.key", () -> Base64.getEncoder().encodeToString(key));
        // 시연용 결제 API도 전체 명세에 남기려고 이 테스트에서만 켠다. 일반 서버의 기본값(꺼짐)은 그대로다.
        registry.add("richreach.demo-payment.enabled", () -> "true");
    }

    @Autowired
    private MockMvc mockMvc;

    /** 만들어진 API 문서를 build/openapi/openapi.json으로 남긴다. CI가 이 파일을 artifact로 올려 프론트가 내려받는다. */
    @Test
    @DisplayName("API 문서(OpenAPI JSON)를 build/openapi/openapi.json으로 저장한다")
    void writesTheOpenApiSpecForDownload() throws Exception {
        String spec = mockMvc.perform(get("/v3/api-docs").with(request -> {
                // 서버 주소가 포트 없이 만들어지지 않게, 로컬 기본 주소(localhost:8080)로 요청한 것처럼 만든다.
                request.setServerName("localhost");
                request.setServerPort(8080);
                return request;
            })).andExpect(status().isOk()).andReturn().getResponse().getContentAsString(java.nio.charset.StandardCharsets.UTF_8);
        java.nio.file.Path out = java.nio.file.Path.of("build", "openapi", "openapi.json");
        java.nio.file.Files.createDirectories(out.getParent());
        // 키를 정렬하고 들여써서 저장한다. 그래야 docs/api/openapi.json과 줄 단위로 비교되고 변경이 diff에 그대로 보인다.
        tools.jackson.databind.json.JsonMapper mapper = tools.jackson.databind.json.JsonMapper.builder()
            .enable(tools.jackson.databind.SerializationFeature.INDENT_OUTPUT)
            .enable(tools.jackson.databind.SerializationFeature.ORDER_MAP_ENTRIES_BY_KEYS).build();
        String normalized = mapper.writeValueAsString(mapper.readValue(spec, Object.class)) + "\n";
        java.nio.file.Files.writeString(out, normalized, java.nio.charset.StandardCharsets.UTF_8);
        org.assertj.core.api.Assertions.assertThat(out).isNotEmptyFile();
    }

    @Test
    @DisplayName("객체 또는 null인 필드는 anyOf로 표현하고, 서버 주소·필수 파라미터·시연 경로가 명세에 있다")
    void nullableReferencesAreAnyOfAndRequiredAndDemoAreDocumented() throws Exception {
        mockMvc.perform(get("/v3/api-docs").with(request -> {
                request.setServerName("localhost");
                request.setServerPort(8080);
                return request;
            }))
            .andExpect(status().isOk())
            // $ref와 type null을 한 스키마에 같이 두면 어떤 값도 통과하지 못한다.
            .andExpect(jsonPath("$.components.schemas.ReportSummary.properties.bestCard.$ref").doesNotExist())
            .andExpect(jsonPath("$.components.schemas.ReportSummary.properties.bestCard.anyOf.length()").value(2))
            .andExpect(jsonPath("$.components.schemas.ManualRecommendationResponse.properties.card.anyOf.length()").value(2))
            // 거래가 없는 달의 리포트는 data가 null이다.
            .andExpect(jsonPath("$.components.schemas.ApiResponseMonthlyReportResponse.properties.data.anyOf.length()").value(2))
            .andExpect(jsonPath("$.servers[0].url").value("http://localhost:8080"))
            .andExpect(jsonPath("$.paths['/api/reports'].get.parameters[?(@.name=='month')].required").value(hasItem(true)))
            .andExpect(jsonPath("$.paths['/api/plans'].get.parameters[?(@.name=='month')].required").value(hasItem(true)))
            .andExpect(jsonPath("$.paths['/api/transactions/demo'].post.summary").isNotEmpty());
    }

    @Test
    @DisplayName("리포트 응답의 핵심 필드에 설명이 있고, null이 될 수 있는 필드가 표시된다")
    void reportSchemaDescribesKeyFieldsAndNullability() throws Exception {
        String report = "$.components.schemas.MonthlyReportResponse";
        mockMvc.perform(get("/v3/api-docs"))
            .andExpect(status().isOk())
            // 최근에 추가한 필드: 가맹점 미확인 거래 정보
            .andExpect(jsonPath("$.components.schemas.DataStatus.properties.unidentifiedCount.description").isNotEmpty())
            .andExpect(jsonPath("$.components.schemas.DataStatus.properties.unidentifiedAmount.description").isNotEmpty())
            .andExpect(jsonPath("$.components.schemas.DataStatus.properties.unidentifiedEstimatedBenefit.description")
                .isNotEmpty())
            .andExpect(jsonPath("$.components.schemas.CardBenefit.properties.estimatedBenefit.description").isNotEmpty())
            // 받은 혜택과 플랜 예상 혜택은 null의 의미가 설명에 있어야 한다
            .andExpect(jsonPath("$.components.schemas.ReportSummary.properties.receivedBenefit.description").isNotEmpty())
            .andExpect(jsonPath("$.components.schemas.ReportSummary.properties.expectedBenefit.description").isNotEmpty())
            // OpenAPI 3.1은 null 허용을 type 배열에 "null"을 넣어 표현한다. (예: ["integer", "null"])
            .andExpect(jsonPath("$.components.schemas.ReportSummary.properties.receivedBenefit.type", hasItem("null")))
            .andExpect(jsonPath("$.components.schemas.CardBenefit.properties.benefit.type", hasItem("null")))
            .andExpect(jsonPath("$.components.schemas.CardBenefit.properties.estimatedBenefit.type", hasItem("null")))
            .andExpect(jsonPath("$.components.schemas.DataStatus.properties.unidentifiedEstimatedBenefit.type",
                hasItem("null")))
            // null이 될 수 없는 필드는 단일 타입이다
            .andExpect(jsonPath("$.components.schemas.DataStatus.properties.unidentifiedCount.type").value("integer"))
            // 리포트 엔드포인트에 요약이 있다
            .andExpect(jsonPath("$.paths['/api/reports'].get.summary").isNotEmpty())
            .andExpect(jsonPath("$.paths['/api/reports/months'].get.summary").isNotEmpty())
            .andExpect(jsonPath(report + ".description").isNotEmpty());
    }

    /**
     * 서로 다른 응답에 같은 이름의 중첩 DTO가 있으면 스펙에서 하나로 합쳐져 한쪽 구조가 틀리게 나온다. (이름은 @Schema(name)으로 분리한다)
     * 예: 리포트의 Summary와 예정지출의 Summary. 아래 이름이 각각 따로 있고 합쳐진 이름이 없어야 한다.
     */
    @Test
    @DisplayName("같은 이름의 중첩 DTO가 서로 덮어쓰지 않고 각각 다른 스키마로 나온다")
    void sameNamedNestedDtosAreSeparateSchemas() throws Exception {
        mockMvc.perform(get("/v3/api-docs"))
            .andExpect(status().isOk())
            // Summary: 리포트 요약과 예정지출 합계는 구조가 전혀 다르다
            .andExpect(jsonPath("$.components.schemas.ReportSummary.properties.receivedBenefit").exists())
            .andExpect(jsonPath("$.components.schemas.PlannedExpensesSummary.properties.withinBudget").exists())
            .andExpect(jsonPath("$.components.schemas.PlannedExpensesSummary.properties.receivedBenefit").doesNotExist())
            // Comparison: 리포트 비교와 카드 추천 비교
            .andExpect(jsonPath("$.components.schemas.ReportComparison.properties.reallocatedBenefit").exists())
            .andExpect(jsonPath("$.components.schemas.RecommendationComparison.properties.expectedBenefit").exists())
            // Performance: 플랜 카드 상세와 카드 추천
            .andExpect(jsonPath("$.components.schemas.PlanCardPerformance.properties.previousMonthSpend").exists())
            .andExpect(jsonPath("$.components.schemas.RecommendationPerformance.properties.monthSpendKrw").exists())
            // Turn: 플랜 챗과 추천 챗
            .andExpect(jsonPath("$.components.schemas.PlanChatTurn").exists())
            .andExpect(jsonPath("$.components.schemas.RecommendationChatTurn").exists())
            // 합쳐진 이름은 남아 있지 않아야 한다
            .andExpect(jsonPath("$.components.schemas.Summary").doesNotExist())
            .andExpect(jsonPath("$.components.schemas.Comparison").doesNotExist())
            .andExpect(jsonPath("$.components.schemas.Performance").doesNotExist())
            .andExpect(jsonPath("$.components.schemas.Turn").doesNotExist());
    }

    @Test
    @DisplayName("월간 플랜과 카드 추천 API에 요약과 핵심 설명이 있다")
    void planAndRecommendationEndpointsAreDocumented() throws Exception {
        mockMvc.perform(get("/v3/api-docs"))
            .andExpect(status().isOk())
            .andExpect(jsonPath("$.paths['/api/plans'].get.summary").isNotEmpty())
            .andExpect(jsonPath("$.paths['/api/plans'].post.summary").isNotEmpty())
            .andExpect(jsonPath("$.paths['/api/plans/budget'].put.summary").isNotEmpty())
            .andExpect(jsonPath("$.paths['/api/plans/{planId}/card-targets'].get.summary").isNotEmpty())
            .andExpect(jsonPath("$.paths['/api/plans/{planId}/categories'].get.summary").isNotEmpty())
            .andExpect(jsonPath("$.paths['/api/recommendations/manual'].post.summary").isNotEmpty())
            .andExpect(jsonPath("$.paths['/api/recommendations/chat'].post.summary").isNotEmpty())
            // 프론트가 헷갈렸던 동작은 설명에 있어야 한다: 배분이 0원인 카드는 목록에 없다 / 재계산은 PUT /budget
            .andExpect(jsonPath("$.paths['/api/plans/{planId}/card-targets'].get.description").value(
                org.hamcrest.Matchers.containsString("배분이 0원인")))
            .andExpect(jsonPath("$.paths['/api/plans'].post.description").value(
                org.hamcrest.Matchers.containsString("PUT /api/plans/budget")))
            .andExpect(jsonPath("$.components.schemas.PlanCardTargetsResponse.properties.cards.description").value(
                org.hamcrest.Matchers.containsString("배분이 0원이면")))
            // 플랜과 추천 응답의 핵심 필드 설명
            .andExpect(jsonPath("$.components.schemas.PlanResponse.properties.expectedBenefit.description").isNotEmpty())
            .andExpect(jsonPath("$.components.schemas.PlanResponse.properties.baselineBenefit.type", hasItem("null")))
            .andExpect(jsonPath("$.components.schemas.ManualRecommendationResponse.properties.type.description")
                .isNotEmpty());
    }

    @Test
    @DisplayName("API 문서에 Bearer(JWT) 인증 방식과 기본 보안 요구가 들어 있다")
    void apiDocsContainBearerScheme() throws Exception {
        mockMvc.perform(get("/v3/api-docs"))
            .andExpect(status().isOk())
            .andExpect(jsonPath("$.components.securitySchemes.bearerAuth.type").value("http"))
            .andExpect(jsonPath("$.components.securitySchemes.bearerAuth.scheme").value("bearer"))
            .andExpect(jsonPath("$.components.securitySchemes.bearerAuth.bearerFormat").value("JWT"))
            .andExpect(jsonPath("$.security[0].bearerAuth").isArray());
    }

    @Test
    @DisplayName("로그인·가입 같은 /api/auth/ API는 토큰이 필요 없다고 표시되고, 로그인이 필요한 API는 기본 요구를 따른다")
    void publicAndProtectedOperationsAreMarkedDifferently() throws Exception {
        mockMvc.perform(get("/v3/api-docs"))
            .andExpect(status().isOk())
            // 토큰이 필요 없는 API: 보안 요구가 빈 배열이다.
            .andExpect(jsonPath("$.paths['/api/auth/login'].post.security").isEmpty())
            .andExpect(jsonPath("$.paths['/api/auth/signup'].post.security").isEmpty())
            .andExpect(jsonPath("$.paths['/api/auth/password/code'].post.security").isEmpty())
            // 로그인이 필요한 API: 개별 설정이 없어서 문서 전체의 기본 보안 요구를 따른다.
            .andExpect(jsonPath("$.paths['/api/card-companies'].get.security").doesNotExist())
            .andExpect(jsonPath("$.paths['/api/connections/agreements'].post.security").doesNotExist());
    }

}
