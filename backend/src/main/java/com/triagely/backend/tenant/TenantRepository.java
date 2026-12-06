package com.triagely.backend.tenant;

import org.springframework.data.jpa.repository.JpaRepository;

import java.util.Optional;

public class TenantRepository {
    Optional<Tenant> findBySlug(String slug) {
        return null;
    }
}
