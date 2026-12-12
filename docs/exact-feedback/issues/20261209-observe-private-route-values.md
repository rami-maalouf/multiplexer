# Observe includes private values in automatic navigation metrics

**Status:** Open
**Systems:** Apple and web Observe exporters
**Severity:** P1
**Author:** External app development team (original author unrecorded)
**Date:** 2026-12-09

An app with a route such as `/room/:id` enabled the Observe launch module. Navigation records put the route template in `expo.route_name`, then include the concrete URL and bound parameters in `expo.custom_params`. Startup trace details may also include dynamic element identifiers. Runtime errors can carry arbitrary messages and stacks.

The app needed a local exporter filter before storage to keep timings and route patterns. A synthetic fixture verified that an identifier present in the URL, route parameters, fallback route, trace and error stack disappeared from the Apple and web records. The route template, timing, fixed diagnostic error and rating survived.

A documented privacy setting that takes an allowlist of route templates and error messages would remove the need to patch both exporters.
