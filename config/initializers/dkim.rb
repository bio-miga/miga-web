# DKIM global configuration
#
# Settings can be overridden from the environment:
#   DKIM_DOMAIN            signing domain (default: microbial-genomes.org)
#   DKIM_SELECTOR          selector, i.e. the <selector>._domainkey DNS record
#                          (default: email)
#   DKIM_PRIVATE_KEY_PATH  PEM private key (default: ../dkim_private.pem)
#
# Key rotation: publish the new public key in DNS under a new selector (e.g.
# s2027._domainkey.microbial-genomes.org) while the old selector stays in
# place, wait for it to propagate, then switch DKIM_SELECTOR and
# DKIM_PRIVATE_KEY_PATH together and restart. Messages are signed with the
# old key up to the switch and with the new key after it, and both remain
# verifiable, so signing never has a gap. Remove the old DNS record once
# messages signed with it are no longer in transit.
if Rails.env.production?
  pem_key = ENV['DKIM_PRIVATE_KEY_PATH'].presence ||
            File.join(Rails.root, '..', 'dkim_private.pem')
  if File.exist?(pem_key)
    Dkim::domain      = ENV.fetch('DKIM_DOMAIN', 'microbial-genomes.org')
    Dkim::selector    = ENV.fetch('DKIM_SELECTOR', 'email')
    Dkim::private_key = File.read(pem_key)

    # This will sign all ActionMailer deliveries
    ActionMailer::Base.register_interceptor(Dkim::Interceptor)
  end
end
