package com.richreach.card.service;

import com.richreach.card.dto.BenefitMetaResponse;
import com.richreach.card.repository.CardProductRepository;
import lombok.RequiredArgsConstructor;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

/** 혜택 데이터의 기준 정보를 읽는다. */
@Service
@RequiredArgsConstructor
public class BenefitMetaService {

    private final CardProductRepository products;

    @Transactional(readOnly = true)
    public BenefitMetaResponse get() {
        return new BenefitMetaResponse(products.findOldestSourceSnapshotDate());
    }

}
