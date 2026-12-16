# **************************************************************************** #
#                                                                              #
#                                                         :::      ::::::::    #
#    Makefile                                           :+:      :+:    :+:    #
#                                                     +:+ +:+         +:+      #
#    By: rarabeto <rarabeto@student.42antananarivo  +#+  +:+       +#+         #
#                                                 +#+#+#+#+#+   +#+            #
#    Created: 2026/12/05 20:13:40 by rarabeto          #+#    #+#              #
#    Updated: 2026/12/05 20:13:41 by rarabeto         ###   ########.fr        #
#                                                                              #
# **************************************************************************** #

NAME	= codexion
CC	= cc
CFLAGS	= -Wall -Wextra -Werror -pthread
SRCDIR	= src
SRCS	= main.c parse.c init.c stop.c time.c log.c heap.c heap_utils.c dongle.c dongle_queue.c dongle_wait.c coder.c coder_init.c run.c monitor.c
SRCS	:= $(addprefix $(SRCDIR)/, $(SRCS))
OBJS	= $(SRCS:.c=.o)

all: $(NAME)

$(NAME): $(OBJS)
	$(CC) $(CFLAGS) $(OBJS) -o $(NAME)

%.o: %.c $(SRCDIR)/codexion.h
	$(CC) $(CFLAGS) -c $< -o $@

clean:
	rm -f $(OBJS)

fclean: clean
	rm -f $(NAME)

re: fclean all

.PHONY: all clean fclean re
