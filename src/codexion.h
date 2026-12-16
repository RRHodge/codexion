/* ************************************************************************** */
/*                                                                            */
/*                                                        :::      ::::::::   */
/*   codexion.h                                         :+:      :+:    :+:   */
/*                                                    +:+ +:+         +:+     */
/*   By: rarabeto <rarabeto@student.42antananarivo  +#+  +:+       +#+        */
/*                                                +#+#+#+#+#+   +#+           */
/*   Created: 2026/12/05 20:10:52 by rarabeto          #+#    #+#             */
/*   Updated: 2026/12/09 12:00:00 by rarabeto         ###   ########.fr       */
/*                                                                            */
/* ************************************************************************** */

#ifndef CODEXION_H
# define CODEXION_H

# include <pthread.h>
# include <stdio.h>
# include <stdlib.h>
# include <string.h>
# include <unistd.h>
# include <limits.h>
# include <time.h>
# include <sys/time.h>

# define USAGE_A "Usage: ./codexion number_of_coders time_to_burnout "
# define USAGE_B "time_to_compile time_to_debug time_to_refactor "
# define USAGE_C "number_of_compiles_required dongle_cooldown "
# define USAGE_D "scheduler(fifo|edf)\n"

enum e_policy
{
	POLICY_FIFO,
	POLICY_EDF
};

typedef struct s_params
{
	int	nb_coders;
	int	time_to_burnout;
	int	time_to_compile;
	int	time_to_debug;
	int	time_to_refactor;
	int	nb_compiles_required;
	int	dongle_cooldown;
	int	scheduler;
}	t_params;

typedef struct s_node
{
	long	key;
	int		id;
}	t_node;

typedef struct s_heap
{
	t_node	*data;
	int		size;
	int		cap;
}	t_heap;

typedef struct s_dongle
{
	pthread_mutex_t	mutex;
	pthread_cond_t	cond;
	int				taken;
	long			available_at;
	t_heap			queue;
}	t_dongle;

typedef struct s_sim
{
	t_params		params;
	long			start_time;
	int				stop;
	long			next_ticket;
	t_dongle		*dongles;
	struct s_coder	*coders;
	pthread_t		monitor;
	pthread_mutex_t	stop_mutex;
	pthread_mutex_t	log_mutex;
	pthread_mutex_t	ticket_mutex;
}	t_sim;

typedef struct s_coder
{
	int				id;
	pthread_t		thread;
	t_sim			*sim;
	t_dongle		*first;
	t_dongle		*second;
	t_dongle		*blocked_on;
	pthread_mutex_t	mutex;
	long			last_compile_start;
	int				nb_compiles;
}	t_coder;

/* parse.c */
int		parse_args(int argc, char **argv, t_params *p);

/* init.c */
int		sim_init(t_sim *sim, t_params *params);
void	sim_destroy(t_sim *sim);

/* stop.c */
int		is_stopped(t_sim *sim);
void	set_stop(t_sim *sim);
void	wake_all(t_sim *sim);

/* time.c */
long	get_time_ms(void);
long	elapsed_ms(long start);
void	smart_sleep(t_sim *sim, long ms);
void	ms_to_timespec(long ms, struct timespec *ts);

/* log.c */
void	log_state(t_sim *sim, int id, const char *msg);
void	log_burnout(t_sim *sim, int id);
int		put_err(const char *msg);

/* heap.c */
int		heap_init(t_heap *h, int cap);
void	heap_destroy(t_heap *h);
int		heap_push(t_heap *h, long key, int id);
int		heap_pop(t_heap *h, t_node *out);
t_node	*heap_top(t_heap *h);

/* heap_utils.c */
int		node_less(t_node *a, t_node *b);
void	node_swap(t_node *a, t_node *b);
void	sift_up(t_heap *h, int i);
void	sift_down(t_heap *h, int i);
int		heap_remove(t_heap *h, int id);

/* dongle.c */
int		dongle_init(t_dongle *d);
void	set_blocked(t_coder *c, t_dongle *d);
void	dongle_destroy(t_dongle *d);
void	wait_on_dongle(t_coder *c, t_dongle *d);
void	dongle_release(t_sim *sim, t_dongle *d);

/* dongle_queue.c */
int		push_requests(t_coder *c, long key);
void	cleanup_requests(t_coder *c);

/* dongle_wait.c */
int		dongles_take(t_coder *c, long key);

/* coder.c */
void	*coder_routine(void *arg);

/* coder_init.c */
int		init_coders(t_sim *sim);
void	destroy_coders(t_coder *coders, int n);

/* monitor.c */
void	*monitor_routine(void *arg);

/* run.c */
int		start_simulation(t_sim *sim);
void	join_coders(t_sim *sim, int n);
void	join_simulation(t_sim *sim);

#endif
