package com.syncpos.repository;

import com.syncpos.domain.entity.User;
import org.springframework.data.jpa.repository.JpaRepository;

import java.util.Optional;

/**
 * User lookup for authentication and task assignment.
 */
public interface UserRepository extends JpaRepository<User, Long> {

    Optional<User> findByUsernameIgnoreCaseAndActiveTrue(String username);

    Optional<User> findByUsername(String username);
}
