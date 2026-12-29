<?php
namespace DSO\ApexKinetic;
defined('ABSPATH') || exit;
if (!is_game_request()) {
    return;
}
$file = __DIR__ . '/play/index.html';
if (!is_readable($file)) {
    status_header(503);
    echo '<a href="' . esc_url(home_url('/app/')) . '">Back to All Apps</a>';
    return;
}
status_header(200);
header('Content-Type: text/html; charset=UTF-8');
header('X-Content-Type-Options: nosniff');
header('Cache-Control: public, max-age=120, s-maxage=300');
if ($_SERVER['REQUEST_METHOD'] === 'HEAD') {
    return;
}
// Use a relative same-origin base URL so WebAssembly/PCK fetches work cleanly
// even when media URLs are rewritten to a CDN.
$href = wp_make_link_relative(plugins_url('play/', __FILE__));
$document = file_get_contents($file);
$title = '<title>APEX KINETIC — 3D Roller Coaster Architect | David Sandy Official</title>';
if (preg_match('~<title>.*?</title>~is', $document)) {
    $document = preg_replace('~<title>.*?</title>~is', $title, $document, 1);
} else {
    $document = preg_replace('~<head>~i', '<head>' . $title, $document, 1);
}
echo preg_replace('~<head>~i', '<head><base href="' . esc_url($href) . '">', $document, 1);
