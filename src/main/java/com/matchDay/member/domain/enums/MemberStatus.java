package com.matchDay.member.domain.enums;

import lombok.AllArgsConstructor;
import lombok.Getter;
import lombok.NoArgsConstructor;

@Getter
@AllArgsConstructor
@NoArgsConstructor
public enum MemberStatus {
    ACTIVE("정상"), SUSPENDED("정지");

    private String status;
}
