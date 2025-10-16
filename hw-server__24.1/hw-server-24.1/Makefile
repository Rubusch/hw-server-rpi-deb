all:
	echo 'no op build rule'
install:
	install Vivado_Lab_Lin_2024.1_0522_2023.tar.gz $(DESTDIR)/x86/root
	install install_config.txt $(DESTDIR)/x86/root
	install hw_server.service $(DESTDIR)/etc/systemd/system
	install hw_server.sh $(DESTDIR)/usr/bin
