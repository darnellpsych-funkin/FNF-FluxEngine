// Funciones para otros .js: import { azar } from 'lib/utiles.js'
export const azar = (desde, hasta) => desde + Math.random() * (hasta - desde);
export const limitar = (n, desde, hasta) => Math.min(hasta, Math.max(desde, n));
