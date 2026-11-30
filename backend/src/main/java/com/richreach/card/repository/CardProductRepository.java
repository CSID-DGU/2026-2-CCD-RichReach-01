package com.richreach.card.repository;

import com.richreach.card.entity.CardProduct;
import java.time.LocalDate;
import java.util.List;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Query;

public interface CardProductRepository extends JpaRepository<CardProduct, Long> {

    /** 한 카드사의 모든 카드 상품. 보유카드를 상품에 매칭할 때 후보로 쓴다. */
    List<CardProduct> findByIssuerCode(String issuerCode);

    /** 모든 카드 상품의 원문 저장일 중 가장 오래된 날짜. 카드 상품이 없으면 {@code null}이다. */
    @Query("select min(p.sourceSnapshotDate) from CardProduct p")
    LocalDate findOldestSourceSnapshotDate();

}
