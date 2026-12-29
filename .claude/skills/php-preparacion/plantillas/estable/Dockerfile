# Versión estable para la red de casa: la imagen del entorno local, con su PHP y sus extensiones.
# Solo se reconstruye con «estable.sh iniciar».
FROM __IMAGEN_ENTORNO__

RUN a2enmod rewrite headers ssl
COPY php.ini "$PHP_INI_DIR/conf.d/zz-estable.ini"
COPY estable.conf /etc/apache2/sites-available/000-default.conf
