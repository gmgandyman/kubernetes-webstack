# Reverse-proxy layer
The Envoy gatewayAPI layer already handles quite a lot of the SNI/TLS
aware L4 routing we may want. So why even have an extra reverse proxy
handling this? A centralized redirection layer across the various web
applications running in the k8s cluster.

In a web stack with a CMS, multiple domains/web services, internal 
developer platform, and versioned API endpoints, the need to redirect 
end-users across the system will grow over time. Worse, multiple
systems must be consulted to find a malfunctioning redirect, and 
the various systems all may implement these 301/302 redirects in
various ways. A centralized redirect system solves this problem.

## Options
1. Do it at the envoy layer
2. Nginx

## Decision
Nginx

## Why
Nginx supports loading its redirect maps into binary trees, which makes
lookups for redirects FAST.

## Why not Envoy
1. Envoy's matcher-tree API is not exposed in the k8s GatewayAPI version
1. An HTTPRoute object only handles only 16 rules, so that could be 
  hundreds of HTTTRoute objects in memory
1. Every change forces a reconfiguration at the etcd level, which gets heavy
