FROM nginx:1.27-alpine
COPY index.html /usr/share/nginx/html/index.html
COPY default.conf.template /etc/nginx/templates/default.conf.template
ENV APP_UPSTREAM=172.16.2.10
EXPOSE 80
