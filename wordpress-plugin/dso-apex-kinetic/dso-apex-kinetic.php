<?php
/**
 * Plugin Name: Apex Kinetic — 3D Roller Coaster Architect
 * Description: Serves the Godot 4 WebGL roller coaster simulation at /app/apex-kinetic/ and adds its listing to the Apps page.
 * Version: 1.0.0
 * Requires at least: 6.0
 * Requires PHP: 7.4
 * Author: David Sandy Official
 * License: GPL-2.0-or-later
 */
namespace DSO\ApexKinetic;
defined('ABSPATH') || exit;

// Single clean route with no stored WordPress post, custom rewrite rule, or DB writes.
function is_game_request() {
    global $wp;
    if (is_admin() || !isset($wp->request, $_SERVER['REQUEST_METHOD'])) {
        return false;
    }
    return in_array($_SERVER['REQUEST_METHOD'], array('GET', 'HEAD'), true)
        && trim((string) $wp->request, '/') === 'app/apex-kinetic'
        && !is_feed() && !is_embed() && !is_preview() && !is_trackback()
        && !is_search() && !is_attachment() && !is_singular();
}

add_filter('pre_handle_404', function ($handled, $query) {
    if ($handled !== false || !is_game_request()) {
        return $handled;
    }
    $query->is_404 = false;
    status_header(200);
    return true;
}, 10, 2);

add_action('send_headers', function () {
    if (is_game_request()) {
        status_header(200);
    }
});

add_filter('redirect_canonical', function ($redirect) {
    return is_game_request() ? false : $redirect;
});

add_filter('template_include', function ($template) {
    return is_game_request() && is_readable(__DIR__ . '/play/index.html')
        ? __DIR__ . '/game-template.php'
        : $template;
}, 100);

function is_gallery_page() {
    return !is_admin() && is_page('app') && !is_feed() && !is_embed()
        && !is_preview() && !(defined('REST_REQUEST') && REST_REQUEST);
}

function is_listed($html) {
    return strpos($html, 'dso-apex-kinetic') !== false
        || strpos($html, '/app/apex-kinetic/') !== false;
}

function game_card() {
    $game = esc_url(home_url('/app/apex-kinetic/'));
    $image = esc_url(plugins_url('play/cover.jpg', __FILE__));
    $repo = esc_url('https://github.com/davidsandyofficial/apex-kinetic');
    return '<div id="dso-apex-kinetic" class="wp-block-column dso-col dso-x-f5d8b30 is-layout-flow wp-block-column-is-layout-flow" style="flex-basis:25%;min-width:0">'
        . '<figure class="wp-block-image aligncenter size-full dso-x-2434684" style="margin-inline:0;max-width:100%"><a href="' . $game . '">'
        . '<img width="720" height="405" style="display:block;width:100%;max-width:100%;height:auto" loading="lazy" decoding="async" class="attachment-full size-full" alt="APEX KINETIC 3D roller coaster park overlooking a sunlit coastal cove" src="' . $image . '"></a></figure>'
        . '<h3 class="wp-block-heading has-text-align-center dso-x-b2a7837">APEX KINETIC</h3>'
        . '<p class="dso-x-e20ad00 wp-block-paragraph">Engineer hyper-realistic steel coasters with live G-force telemetry and manage a coastal cliffside theme park.</p>'
        . '<div class="wp-block-buttons is-content-justification-center is-layout-flex wp-block-buttons-is-layout-flex">'
        . '<div class="wp-block-button dso-x-3c35c7b"><a class="wp-block-button__link wp-element-button" style="display:inline-block;box-sizing:border-box;max-width:100%;text-align:center;line-height:1.35" href="' . $game . '">Play Apex Kinetic</a></div>'
        . '</div>'
        . '<p class="dso-github-source"><a href="' . $repo . '" target="_blank" rel="noopener noreferrer" aria-label="Source on GitHub for Apex Kinetic">Source on GitHub</a></p>'
        . '</div>';
}

add_filter('render_block_core/columns', function ($html) {
    if (!is_gallery_page() || is_listed($html)) {
        return $html;
    }
    if (strpos($html, '/app/daily-bread/') === false && strpos($html, '/app/wingsuit/') === false && strpos($html, '/app/pickleball/') === false) {
        return $html;
    }
    $pos = strripos($html, '</div>');
    if ($pos === false || trim(substr($html, $pos + 6)) !== '') {
        return $html;
    }
    return substr_replace($html, game_card(), $pos, 0);
}, 35);

// Fallback for static page presentation if block filters are bypassed.
add_filter('the_content', function ($html) {
    if (!is_gallery_page() || !is_main_query() || !in_the_loop() || is_listed($html)) {
        return $html;
    }
    if (strpos($html, '/app/daily-bread/') === false && strpos($html, '/app/wingsuit/') === false && strpos($html, '/app/pickleball/') === false) {
        return $html;
    }
    $row = '~<a\b[^>]*href=["\'][^"\']*/app/(?:wingsuit|pickleball|daily-bread)/["\'][^>]*>[^<]+</a>\s*</div>\s*</div>(?:\s*<p class="dso-github-source">.*?</p>)?\s*</div>~is';
    if (!preg_match_all($row, $html, $matches, PREG_OFFSET_CAPTURE)) {
        return $html;
    }
    $end = end($matches[0]);
    return substr_replace($html, game_card(), $end[1] + strlen($end[0]), 0);
}, 45);
