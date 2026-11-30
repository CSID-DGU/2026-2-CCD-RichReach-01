package com.richreach.card.service;

import static org.assertj.core.api.Assertions.assertThat;
import java.io.StringReader;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.*;
import org.apache.commons.csv.CSVFormat;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.condition.EnabledIfEnvironmentVariable;

/** Optional local corpus replay: no API calls and no common DB writes. */
@EnabledIfEnvironmentVariable(named="RAG_CORPUS_CSV", matches=".+")
class CardEvidenceCorpusTest {
    @Test
    void retrievedEvidenceRemainsWithinEachCardAndSupportsNaturalQuestions() throws Exception {
        var format=CSVFormat.DEFAULT.builder().setHeader().setSkipHeaderRecord(true).build();
        Map<String,List<CardEvidenceService.Source>> cards=new LinkedHashMap<>();
        String csv=Files.readString(Path.of(System.getenv("RAG_CORPUS_CSV"))).replace("\uFEFF", "");
        try(var parser=format.parse(new StringReader(csv))) {
            for(var row:parser) cards.computeIfAbsent(row.get("issuer_code")+"/"+row.get("card_id"), k->new ArrayList<>())
                .add(new CardEvidenceService.Source(row.get("scope_id"),row.get("source_url"),row.get("scope_text")));
        }
        assertThat(cards.size()).isGreaterThanOrEqualTo(300);
        int cases=0; List<Long> times=new ArrayList<>();
        for(var card:cards.entrySet()) {
            String word=List.of("스타벅스","영화","주유","커피","편의점","포인트","마일리지","연회비")
                .stream().filter(w->card.getValue().stream().anyMatch(s->s.text().contains(w))).findFirst().orElse(null);
            if(word==null) continue;
            long started=System.nanoTime();
            var ranked=CardEvidenceService.rank(card.getValue(),word+"에서는 어떤 혜택이 있나요?");
            times.add((System.nanoTime()-started)/1000000);
            assertThat(ranked).as(card.getKey()+" "+word).isNotEmpty();
            assertThat(ranked.get(0).citation().excerpt()).contains(word);
            Set<String> allowed=new HashSet<>();
            card.getValue().forEach(s->allowed.add(s.scopeId()));
            for(var hit:ranked.stream().limit(3).toList()) {
                String id=hit.citation().citationId();
                assertThat(allowed).contains(id.substring(0,id.lastIndexOf('#')));
            }
            cases++;
        }
        assertThat(cases).isGreaterThanOrEqualTo(250);
        times.sort(Long::compareTo);
        System.out.println("CORPUS cards="+cards.size()+" cases="+cases+" p50Ms="+times.get(times.size()/2)
            +" p95Ms="+times.get((int)(times.size()*0.95))+" maxMs="+times.get(times.size()-1));
    }
}
