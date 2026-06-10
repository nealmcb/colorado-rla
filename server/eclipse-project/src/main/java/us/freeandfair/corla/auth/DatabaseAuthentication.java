/*
 * Free & Fair Colorado RLA System
 * 
 * @title ColoradoRLA
 * @created Aug 27, 2017
 * @copyright 2017 Colorado Department of State
 * @license SPDX-License-Identifier: AGPL-3.0-or-later
 * @creator Joseph R. Kiniry <kiniry@freeandfair.us>
 * @description A system to assist in conducting statewide risk-limiting audits.
 */

package us.freeandfair.corla.auth;

import java.security.MessageDigest;
import java.security.NoSuchAlgorithmException;
import java.security.SecureRandom;
import java.util.Random;

import spark.Request;
import spark.Response;

import us.freeandfair.corla.Main;
import us.freeandfair.corla.model.Administrator;
import us.freeandfair.corla.query.AdministratorQueries;

/**
 * A demonstration implementation of AuthenticationInterface used during
 * development to mock an actual back-end authentication system.
 * 
 * @author Joseph R. Kiniry <kiniry@freeandfair.us>
 * @author Daniel M. Zimmerman <dmz@freeandfair.us>
 * @version 1.0.0
 * @trace authentication
 */
@SuppressWarnings("PMD.AtLeastOneConstructor")
public final class DatabaseAuthentication extends AbstractAuthentication {
  /**
   * {@inheritDoc}
   */
  @Override
  public boolean secondFactorAuthenticate(final Request the_request,
                                          final String the_username, 
                                          final String the_second_factor) {
    // skip, as we do not implement a second factor in test mode
    return true;
  }

  /**
   * {@inheritDoc}
   * The returned AuthenticationResult's second factor challenge is a random
   * triple of three uppercase characters early in the alphabet, similar to
   * that which simple code cards use.
   */
  @Override
  @SuppressWarnings({"PMD.ConsecutiveLiteralAppends", "checkstyle:magicnumber"})
  public AuthenticationResult traditionalAuthenticate(final Request the_request,
                                                      final Response the_response,
                                                      final String the_username,
                                                      final String the_password) {
    final Administrator admin =
        AdministratorQueries.byUsername(the_username);
    final boolean authenticated = admin != null && checkPassword(the_password, admin.passwordHash());
    final Random random = new SecureRandom();
    final StringBuilder sb = new StringBuilder();
    for (int i = 0; i < 3; i++) {
      sb.append('[');
      sb.append(Character.toString((char) ('A' + random.nextInt(9))));
      sb.append(',');
      sb.append(random.nextInt(8) + 1);
      sb.append("] ");
    }
    return new AuthenticationResult(authenticated, sb.toString().trim());
  }

  private boolean checkPassword(final String the_password, final String the_stored_hash) {
    if (the_stored_hash == null || the_stored_hash.isEmpty()) {
      return true; // no password set: allow any (backward-compat with unseeded accounts)
    }
    try {
      final MessageDigest digest = MessageDigest.getInstance("SHA-256");
      final byte[] hash = digest.digest(the_password.getBytes(java.nio.charset.StandardCharsets.UTF_8));
      final StringBuilder hex = new StringBuilder();
      for (byte b : hash) {
        hex.append(String.format("%02x", b));
      }
      return hex.toString().equals(the_stored_hash);
    } catch (final NoSuchAlgorithmException e) {
      Main.LOGGER.error("SHA-256 not available", e);
      return false;
    }
  }
  
  /**
   * {@inheritDoc}
   */
  @Override
  public void traditionalDeauthenticate(final Request the_request,
                                        final String the_username) {
    the_request.session().removeAttribute(ADMIN);
    the_request.session().removeAttribute(CHALLENGE);
    Main.LOGGER.info("session is now traditionally deauthenticated");
  }

  /**
   * {@inheritDoc}
   */
  @Override
  public void twoFactorDeauthenticate(final Request the_request,
                                      final String the_username) {
    the_request.session().removeAttribute(ADMIN);
    the_request.session().removeAttribute(CHALLENGE);
    Main.LOGGER.info("session is now second factor deauthenticated");
  }
}
